import Foundation

/// Gerçek macOS uygulamalarını CoreAudio üzerinden keşfeden ve kullanıcı ayarlarına göre
/// Process Tap ses yönlendirmesini yöneten Faz 3 ses motoru.
@MainActor
final class CoreAudioEngine: AudioEngineProtocol {
    let engineDisplayName: String = "CoreAudio Tap (Faz 3)"
    private(set) var lastErrorMessage: String?
    var onAppsChanged: (() -> Void)?

    private let provider: any AudioProcessProviderProtocol
    private let tapController: any AudioTapControllerProtocol
    private var volumeStateByPID: [pid_t: AppVolumeState] = [:]
    private var audioObjectIDsByPID: [pid_t: [UInt32]] = [:]

    init(
        provider: any AudioProcessProviderProtocol = CoreAudioProcessProvider(),
        tapController: any AudioTapControllerProtocol = CoreAudioTapController()
    ) {
        self.provider = provider
        self.tapController = tapController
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

        // Kapanan uygulamaların eski PID kayıtlarını ve aktif tap'lerini temizle
        let activePIDs = Set(groupedByPID.keys)
        for trackedPID in volumeStateByPID.keys where !activePIDs.contains(trackedPID) {
            volumeStateByPID.removeValue(forKey: trackedPID)
            audioObjectIDsByPID.removeValue(forKey: trackedPID)
            tapController.removeTap(for: trackedPID)
        }

        var apps: [AudioApp] = []
        apps.reserveCapacity(groupedByPID.count)

        for entry in groupedByPID.values {
            let savedState = volumeStateByPID[entry.pid] ?? AppVolumeState()
            volumeStateByPID[entry.pid] = savedState
            audioObjectIDsByPID[entry.pid] = entry.audioObjectIDs

            let effectiveVolume = savedState.isMuted ? 0.0 : savedState.volume
            if effectiveVolume < 0.999 {
                if let error = tapController.syncTap(
                    for: entry.pid,
                    processObjectIDs: entry.audioObjectIDs,
                    effectiveVolume: effectiveVolume
                ) {
                    lastErrorMessage = error
                }
            }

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
        syncTap(for: pid, state: state)
    }

    func setMuted(_ isMuted: Bool, for pid: pid_t) {
        var state = volumeStateByPID[pid] ?? AppVolumeState()
        state.setMuted(isMuted)
        volumeStateByPID[pid] = state
        syncTap(for: pid, state: state)
    }

    func resetAllVolumes() {
        for pid in volumeStateByPID.keys {
            var state = volumeStateByPID[pid] ?? AppVolumeState()
            state.reset()
            volumeStateByPID[pid] = state
        }
        tapController.stopAllTaps()
        lastErrorMessage = nil
    }

    func stopAllTaps() {
        tapController.stopAllTaps()
        lastErrorMessage = nil
    }

    private func syncTap(for pid: pid_t, state: AppVolumeState) {
        let effectiveVolume = state.isMuted ? 0.0 : state.volume
        let objectIDs = audioObjectIDsByPID[pid] ?? []
        lastErrorMessage = tapController.syncTap(
            for: pid,
            processObjectIDs: objectIDs,
            effectiveVolume: effectiveVolume
        )
    }
}
