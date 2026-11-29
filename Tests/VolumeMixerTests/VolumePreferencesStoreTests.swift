import XCTest
@testable import VolumeMixer

final class VolumePreferencesStoreTests: XCTestCase {
    @MainActor
    func testSavesAndReloadsStateAcrossStoreInstances() {
        let suiteName = "com.aemirbsl.volumemixer.tests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("UserDefaults suite oluşturulamadı")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let firstStore = UserDefaultsVolumeStore(userDefaults: defaults)
        firstStore.saveState(
            AppVolumeState(volume: 0.32, isMuted: false, lastNonZeroVolume: 0.32),
            for: "com.spotify.client"
        )
        firstStore.saveState(
            AppVolumeState(volume: 0.65, isMuted: true, lastNonZeroVolume: 0.65),
            for: "company.thebrowser.Browser"
        )

        // Yeni bir store örneği oluşturularak diske kalıcı yazıldığı doğrulanır
        let reloadedStore = UserDefaultsVolumeStore(userDefaults: defaults)
        let spotify = reloadedStore.loadState(for: "com.spotify.client")
        let browser = reloadedStore.loadState(for: "company.thebrowser.Browser")

        XCTAssertEqual(spotify?.volume ?? -1, 0.32, accuracy: 0.0001)
        XCTAssertEqual(spotify?.isMuted, false)
        XCTAssertEqual(browser?.volume ?? -1, 0.65, accuracy: 0.0001)
        XCTAssertEqual(browser?.isMuted, true)
    }

    @MainActor
    func testSavingFullUnmutedVolumeRemovesPersistedEntry() {
        let suiteName = "com.aemirbsl.volumemixer.tests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("UserDefaults suite oluşturulamadı")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserDefaultsVolumeStore(userDefaults: defaults)
        store.saveState(AppVolumeState(volume: 0.4, isMuted: false), for: "com.apple.Safari")
        XCTAssertNotNil(store.loadState(for: "com.apple.Safari"))

        store.saveState(AppVolumeState(volume: 1.0, isMuted: false), for: "com.apple.Safari")
        XCTAssertNil(store.loadState(for: "com.apple.Safari"))
    }

    @MainActor
    func testClearAllRemovesAllEntries() {
        let suiteName = "com.aemirbsl.volumemixer.tests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("UserDefaults suite oluşturulamadı")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserDefaultsVolumeStore(userDefaults: defaults)
        store.saveState(AppVolumeState(volume: 0.2, isMuted: false), for: "com.spotify.client")
        store.saveState(AppVolumeState(volume: 0.5, isMuted: true), for: "com.apple.Safari")

        store.clearAll()

        let reloaded = UserDefaultsVolumeStore(userDefaults: defaults)
        XCTAssertNil(reloaded.loadState(for: "com.spotify.client"))
        XCTAssertNil(reloaded.loadState(for: "com.apple.Safari"))
    }
}
