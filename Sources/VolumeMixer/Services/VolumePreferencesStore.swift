import Foundation

/// Diskte JSON olarak saklanan tekil uygulama ses/susturma kaydı.
struct PersistedVolumeEntry: Codable, Equatable, Sendable {
    let volume: Float
    let isMuted: Bool
    let lastNonZeroVolume: Float
}

/// Uygulama ses tercihlerini kalıcı olarak saklayan soyut depo sözleşmesi.
@MainActor
protocol VolumePreferencesStoreProtocol: AnyObject {
    func loadState(for bundleIdentifier: String) -> AppVolumeState?
    func saveState(_ state: AppVolumeState, for bundleIdentifier: String)
    func removeState(for bundleIdentifier: String)
    func clearAll()
}

/// Uygulamaların ses seviyelerini `bundleIdentifier` anahtarıyla `UserDefaults` içinde saklar.
/// Varsayılan (%100, susturulmamış) durumdaki uygulamalar için diskte gereksiz kayıt tutmaz.
@MainActor
final class UserDefaultsVolumeStore: VolumePreferencesStoreProtocol {
    private let userDefaults: UserDefaults
    private let storageKey: String
    private var entriesByBundleID: [String: PersistedVolumeEntry]

    init(
        userDefaults: UserDefaults = .standard,
        storageKey: String = "com.aemirbsl.volumemixer.savedVolumes"
    ) {
        self.userDefaults = userDefaults
        self.storageKey = storageKey

        if let data = userDefaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([String: PersistedVolumeEntry].self, from: data) {
            self.entriesByBundleID = decoded
        } else {
            self.entriesByBundleID = [:]
        }
    }

    func loadState(for bundleIdentifier: String) -> AppVolumeState? {
        guard let entry = entriesByBundleID[bundleIdentifier] else { return nil }
        return AppVolumeState(
            volume: entry.volume,
            isMuted: entry.isMuted,
            lastNonZeroVolume: entry.lastNonZeroVolume
        )
    }

    func saveState(_ state: AppVolumeState, for bundleIdentifier: String) {
        guard !bundleIdentifier.isEmpty else { return }

        if !state.isMuted && state.volume >= 0.999 {
            if entriesByBundleID.removeValue(forKey: bundleIdentifier) != nil {
                persist()
            }
            return
        }

        let entry = PersistedVolumeEntry(
            volume: state.volume,
            isMuted: state.isMuted,
            lastNonZeroVolume: state.lastNonZeroVolume
        )
        if entriesByBundleID[bundleIdentifier] != entry {
            entriesByBundleID[bundleIdentifier] = entry
            persist()
        }
    }

    func removeState(for bundleIdentifier: String) {
        if entriesByBundleID.removeValue(forKey: bundleIdentifier) != nil {
            persist()
        }
    }

    func clearAll() {
        guard !entriesByBundleID.isEmpty else { return }
        entriesByBundleID.removeAll()
        userDefaults.removeObject(forKey: storageKey)
    }

    private func persist() {
        if entriesByBundleID.isEmpty {
            userDefaults.removeObject(forKey: storageKey)
            return
        }
        if let encoded = try? JSONEncoder().encode(entriesByBundleID) {
            userDefaults.set(encoded, forKey: storageKey)
        }
    }
}
