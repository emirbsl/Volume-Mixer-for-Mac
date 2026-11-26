import Foundation

/// Faz 1 arayüz geliştirme ve testleri için bellekte çalışan sahte (mock) ses motoru.
/// PID -> AudioApp eşlemesi için O(1) erişimli Dictionary (Hash Map) kullanır.
@MainActor
final class MockAudioEngine: AudioEngineProtocol {
    private var appsByPID: [pid_t: AudioApp]
    private var orderedPIDs: [pid_t]

    init(initialApps: [AudioApp] = MockAudioEngine.defaultApps) {
        var map: [pid_t: AudioApp] = [:]
        var order: [pid_t] = []
        map.reserveCapacity(initialApps.count)
        order.reserveCapacity(initialApps.count)

        for app in initialApps {
            map[app.id] = app
            order.append(app.id)
        }

        self.appsByPID = map
        self.orderedPIDs = order
    }

    func fetchActiveApps() -> [AudioApp] {
        orderedPIDs.compactMap { appsByPID[$0] }
    }

    func setVolume(_ volume: Float, for pid: pid_t) {
        guard var app = appsByPID[pid] else { return }

        let clamped = AudioApp.clamp(volume)
        app.volume = clamped

        if clamped > 0 {
            app.lastNonZeroVolume = clamped
            app.isMuted = false
        } else {
            app.isMuted = true
        }

        appsByPID[pid] = app
    }

    func setMuted(_ isMuted: Bool, for pid: pid_t) {
        guard var app = appsByPID[pid] else { return }

        app.isMuted = isMuted
        if !isMuted && app.volume == 0 {
            app.volume = app.lastNonZeroVolume > 0 ? app.lastNonZeroVolume : 0.5
        }

        appsByPID[pid] = app
    }

    func resetAllVolumes() {
        for pid in orderedPIDs {
            guard var app = appsByPID[pid] else { continue }
            app.volume = 1.0
            app.lastNonZeroVolume = 1.0
            app.isMuted = false
            appsByPID[pid] = app
        }
    }

    static let defaultApps: [AudioApp] = [
        AudioApp(
            id: 1001,
            name: "Spotify",
            bundleIdentifier: "com.spotify.client",
            volume: 0.80,
            isMuted: false,
            mockSymbolName: "music.note",
            mockTintHex: 0x1DB954
        ),
        AudioApp(
            id: 1002,
            name: "Safari",
            bundleIdentifier: "com.apple.Safari",
            volume: 0.45,
            isMuted: false,
            mockSymbolName: "safari.fill",
            mockTintHex: 0x1D9BF0
        ),
        AudioApp(
            id: 1003,
            name: "Discord",
            bundleIdentifier: "com.hnc.Discord",
            volume: 1.00,
            isMuted: false,
            mockSymbolName: "bubble.left.and.bubble.right.fill",
            mockTintHex: 0x5865F2
        ),
        AudioApp(
            id: 1004,
            name: "Zoom",
            bundleIdentifier: "us.zoom.xos",
            volume: 0.00,
            isMuted: true,
            lastNonZeroVolume: 0.50,
            mockSymbolName: "video.fill",
            mockTintHex: 0x2D8CFF
        )
    ]
}
