import Foundation

/// Gerçek macOS uygulamalarını CoreAudio üzerinden keşfeden ve kullanıcı ayarlarını
/// PID bazlı Hash Map'te saklayan Faz 2 ses motoru.
@MainActor
final class CoreAudioEngine: AudioEngineProtocol {
    let engineDisplayName: String = "CoreAudio Keşif (Faz 2)"
    var onAppsChanged: (() -> Void)?

    private let provider: any AudioProcessProviderProtocol
    private var volumeStateByPID: [pid_t: AppVolumeState] = [:]

    init(provider: any AudioProcessProviderProtocol = CoreAudioProcessProvider()) {
        self.provider = provider
        self.provider.onProcessesChanged = { [weak self] in
            self?.onAppsChanged?()
        }
        self.provider.startObserving()
    }

    func fetchActiveApps() -> [AudioApp] {
        let rawProcesses = provider.fetchRawAudioProcesses()

        struct GroupedApp {
            let pid: pid_t
            let name: String
            let bundleIdentifier: String
            var audioObjectIDs: [UInt32]
            var isPlayingAudio: Bool
        }

        var groupedByPID: [pid_t: GroupedApp] = [:]
        groupedByPID.reserveCapacity(rawProcesses.count)

        for process in rawProcesses {
            if var existing = groupedByPID[process.resolvedAppPID] {
                if !existing.audioObjectIDs.contains(process.audioObjectID) {
                    existing.audioObjectIDs.append(process.audioObjectID)
                }
                existing.isPlayingAudio = existing.isPlayingAudio || process.isRunningOutput
                groupedByPID[process.resolvedAppPID] = existing
            } else {
                groupedByPID[process.resolvedAppPID] = GroupedApp(
                    pid: process.resolvedAppPID,
                    name: process.resolvedAppName,
                    bundleIdentifier: process.resolvedBundleIdentifier,
                    audioObjectIDs: [process.audioObjectID],
                    isPlayingAudio: process.isRunningOutput
                )
            }
        }

        // Kapanan uygulamaların eski PID kayıtlarını temizle (PID geri dönüşüm çakışmalarını önler)
        let activePIDs = Set(groupedByPID.keys)
        for trackedPID in volumeStateByPID.keys where !activePIDs.contains(trackedPID) {
            volumeStateByPID.removeValue(forKey: trackedPID)
        }

        var apps: [AudioApp] = []
        apps.reserveCapacity(groupedByPID.count)

        for entry in groupedByPID.values {
            let savedState = volumeStateByPID[entry.pid] ?? AppVolumeState()
            volumeStateByPID[entry.pid] = savedState

            apps.append(
                AudioApp(
                    id: entry.pid,
                    name: entry.name,
                    bundleIdentifier: entry.bundleIdentifier,
                    volume: savedState.volume,
                    isMuted: savedState.isMuted,
                    lastNonZeroVolume: savedState.lastNonZeroVolume,
                    audioObjectIDs: entry.audioObjectIDs,
                    isPlayingAudio: entry.isPlayingAudio
                )
            )
        }

        return apps.sorted { lhs, rhs in
            if lhs.isPlayingAudio != rhs.isPlayingAudio {
                return lhs.isPlayingAudio && !rhs.isPlayingAudio
            }
            let nameOrder = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            if nameOrder != .orderedSame {
                return nameOrder == .orderedAscending
            }
            return lhs.id < rhs.id
        }
    }

    func setVolume(_ volume: Float, for pid: pid_t) {
        var state = volumeStateByPID[pid] ?? AppVolumeState()
        state.setVolume(volume)
        volumeStateByPID[pid] = state
    }

    func setMuted(_ isMuted: Bool, for pid: pid_t) {
        var state = volumeStateByPID[pid] ?? AppVolumeState()
        state.setMuted(isMuted)
        volumeStateByPID[pid] = state
    }

    func resetAllVolumes() {
        for pid in volumeStateByPID.keys {
            var state = volumeStateByPID[pid] ?? AppVolumeState()
            state.reset()
            volumeStateByPID[pid] = state
        }
    }
}
