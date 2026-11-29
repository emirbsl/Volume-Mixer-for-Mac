import Foundation
import Observation

/// SwiftUI görünümleri ile ses motoru arasındaki durumu yöneten ViewModel (MVVM).
@MainActor
@Observable
final class MixerViewModel {
    private let engine: any AudioEngineProtocol

    private(set) var apps: [AudioApp] = []
    var isShowingSettings: Bool = false
    var isPopoverVisible: Bool = false
    var launchAtLoginPlaceholder: Bool = false

    var engineDisplayName: String {
        engine.engineDisplayName
    }

    var currentOutputDeviceName: String {
        engine.currentOutputDeviceName
    }

    var lastErrorMessage: String? {
        engine.lastErrorMessage
    }

    init(engine: any AudioEngineProtocol) {
        self.engine = engine
        self.engine.onAppsChanged = { [weak self] in
            self?.refreshApps()
        }
        refreshApps()
    }

    func refreshApps() {
        apps = engine.fetchActiveApps()
    }

    func updateVolume(for pid: pid_t, to newValue: Float) {
        engine.setVolume(newValue, for: pid)
        refreshApps()
    }

    func toggleMute(for pid: pid_t) {
        guard let currentApp = apps.first(where: { $0.id == pid }) else { return }
        engine.setMuted(!currentApp.isMuted, for: pid)
        refreshApps()
    }

    func resetAllVolumes() {
        engine.resetAllVolumes()
        refreshApps()
    }

    func shutdown() {
        engine.stopAllTaps()
    }
}
