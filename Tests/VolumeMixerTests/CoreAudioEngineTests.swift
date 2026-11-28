import XCTest
@testable import VolumeMixer

@MainActor
private final class StubAudioProcessProvider: AudioProcessProviderProtocol {
    var onProcessesChanged: (() -> Void)?
    var processes: [RawAudioProcess] = []
    private(set) var didStartObserving = false

    func fetchRawAudioProcesses() -> [RawAudioProcess] {
        processes
    }

    func startObserving() {
        didStartObserving = true
    }

    func stopObserving() {
        didStartObserving = false
    }

    func triggerChange() {
        onProcessesChanged?()
    }
}

@MainActor
private final class SpyTapController: AudioTapControllerProtocol {
    struct SyncCall: Equatable {
        let pid: pid_t
        let objectIDs: [UInt32]
        let volume: Float
    }

    private(set) var activeTaps: [pid_t: [UInt32]] = [:]
    private(set) var syncCalls: [SyncCall] = []
    private(set) var removedPIDs: [pid_t] = []
    private(set) var stopAllCallCount = 0

    func syncTap(for pid: pid_t, processObjectIDs: [UInt32], effectiveVolume: Float) -> String? {
        syncCalls.append(SyncCall(pid: pid, objectIDs: processObjectIDs, volume: effectiveVolume))
        if effectiveVolume < 0.999, !processObjectIDs.isEmpty {
            activeTaps[pid] = processObjectIDs
        } else {
            activeTaps.removeValue(forKey: pid)
        }
        return nil
    }

    func removeTap(for pid: pid_t) {
        removedPIDs.append(pid)
        activeTaps.removeValue(forKey: pid)
    }

    func stopAllTaps() {
        stopAllCallCount += 1
        activeTaps.removeAll()
    }
}

final class CoreAudioEngineTests: XCTestCase {
    @MainActor
    func testGroupsHelperProcessesUnderSingleUserApp() {
        let provider = StubAudioProcessProvider()
        let tapController = SpyTapController()
        provider.processes = [
            RawAudioProcess(
                audioObjectID: 101,
                pid: 5001,
                bundleIdentifier: "com.google.Chrome",
                isRunningOutput: false,
                resolvedAppPID: 5000,
                resolvedAppName: "Google Chrome",
                resolvedBundleIdentifier: "com.google.Chrome"
            ),
            RawAudioProcess(
                audioObjectID: 102,
                pid: 5002,
                bundleIdentifier: "com.google.Chrome.helper",
                isRunningOutput: true,
                resolvedAppPID: 5000,
                resolvedAppName: "Google Chrome",
                resolvedBundleIdentifier: "com.google.Chrome"
            )
        ]

        let engine = CoreAudioEngine(provider: provider, tapController: tapController)
        XCTAssertTrue(provider.didStartObserving)

        let apps = engine.fetchActiveApps()
        XCTAssertEqual(apps.count, 1)
        XCTAssertEqual(apps.first?.id, 5000)
        XCTAssertEqual(apps.first?.name, "Google Chrome")
        XCTAssertEqual(apps.first?.audioObjectIDs, [101, 102])
        XCTAssertEqual(apps.first?.isPlayingAudio, true)
    }

    @MainActor
    func testPreservesVolumeAndMuteStateAcrossRefreshes() {
        let provider = StubAudioProcessProvider()
        let tapController = SpyTapController()
        provider.processes = [
            RawAudioProcess(
                audioObjectID: 201,
                pid: 6001,
                bundleIdentifier: "com.spotify.client",
                isRunningOutput: true,
                resolvedAppPID: 6000,
                resolvedAppName: "Spotify",
                resolvedBundleIdentifier: "com.spotify.client"
            )
        ]

        let engine = CoreAudioEngine(provider: provider, tapController: tapController)
        _ = engine.fetchActiveApps()

        engine.setVolume(0.35, for: 6000)
        // Yeni bir helper process eklense bile kullanıcının ses ayarı korunmalı
        provider.processes.append(
            RawAudioProcess(
                audioObjectID: 202,
                pid: 6002,
                bundleIdentifier: "com.spotify.client.helper",
                isRunningOutput: true,
                resolvedAppPID: 6000,
                resolvedAppName: "Spotify",
                resolvedBundleIdentifier: "com.spotify.client"
            )
        )

        let updated = engine.fetchActiveApps()
        XCTAssertEqual(updated.first?.displayPercentage, 35)

        engine.setMuted(true, for: 6000)
        XCTAssertEqual(engine.fetchActiveApps().first?.displayPercentage, 0)

        engine.setMuted(false, for: 6000)
        XCTAssertEqual(engine.fetchActiveApps().first?.displayPercentage, 35)
    }

    @MainActor
    func testSortsPlayingAppsFirstThenAlphabetically() {
        let provider = StubAudioProcessProvider()
        let tapController = SpyTapController()
        provider.processes = [
            RawAudioProcess(
                audioObjectID: 1,
                pid: 300,
                bundleIdentifier: "us.zoom.xos",
                isRunningOutput: false,
                resolvedAppPID: 300,
                resolvedAppName: "Zoom",
                resolvedBundleIdentifier: "us.zoom.xos"
            ),
            RawAudioProcess(
                audioObjectID: 2,
                pid: 100,
                bundleIdentifier: "com.hnc.Discord",
                isRunningOutput: false,
                resolvedAppPID: 100,
                resolvedAppName: "Discord",
                resolvedBundleIdentifier: "com.hnc.Discord"
            ),
            RawAudioProcess(
                audioObjectID: 3,
                pid: 200,
                bundleIdentifier: "com.spotify.client",
                isRunningOutput: true,
                resolvedAppPID: 200,
                resolvedAppName: "Spotify",
                resolvedBundleIdentifier: "com.spotify.client"
            )
        ]

        let engine = CoreAudioEngine(provider: provider, tapController: tapController)
        let apps = engine.fetchActiveApps()

        XCTAssertEqual(apps.map(\.name), ["Spotify", "Discord", "Zoom"])
    }

    @MainActor
    func testResetAllVolumesRestoresEveryAppTo100Percent() {
        let provider = StubAudioProcessProvider()
        let tapController = SpyTapController()
        provider.processes = [
            RawAudioProcess(
                audioObjectID: 1,
                pid: 10,
                bundleIdentifier: "com.spotify.client",
                isRunningOutput: true,
                resolvedAppPID: 10,
                resolvedAppName: "Spotify",
                resolvedBundleIdentifier: "com.spotify.client"
            ),
            RawAudioProcess(
                audioObjectID: 2,
                pid: 20,
                bundleIdentifier: "com.apple.Safari",
                isRunningOutput: false,
                resolvedAppPID: 20,
                resolvedAppName: "Safari",
                resolvedBundleIdentifier: "com.apple.Safari"
            )
        ]

        let engine = CoreAudioEngine(provider: provider, tapController: tapController)
        _ = engine.fetchActiveApps()
        engine.setVolume(0.25, for: 10)
        engine.setMuted(true, for: 20)

        engine.resetAllVolumes()

        let apps = engine.fetchActiveApps()
        XCTAssertEqual(apps.map(\.displayPercentage), [100, 100])
        XCTAssertTrue(apps.allSatisfy { !$0.isMuted })
        XCTAssertGreaterThanOrEqual(tapController.stopAllCallCount, 1)
    }

    @MainActor
    func testReactiveCallbackUpdatesViewModelWhenProcessesChange() {
        let provider = StubAudioProcessProvider()
        let tapController = SpyTapController()
        let engine = CoreAudioEngine(provider: provider, tapController: tapController)
        let viewModel = MixerViewModel(engine: engine)

        XCTAssertTrue(viewModel.apps.isEmpty)

        provider.processes = [
            RawAudioProcess(
                audioObjectID: 77,
                pid: 700,
                bundleIdentifier: "com.spotify.client",
                isRunningOutput: true,
                resolvedAppPID: 700,
                resolvedAppName: "Spotify",
                resolvedBundleIdentifier: "com.spotify.client"
            )
        ]
        provider.triggerChange()

        XCTAssertEqual(viewModel.apps.count, 1)
        XCTAssertEqual(viewModel.apps.first?.name, "Spotify")
    }

    @MainActor
    func testLoweringVolumeStartsTapAndResettingTo100RemovesTap() {
        let provider = StubAudioProcessProvider()
        let tapController = SpyTapController()
        provider.processes = [
            RawAudioProcess(
                audioObjectID: 55,
                pid: 800,
                bundleIdentifier: "com.spotify.client",
                isRunningOutput: true,
                resolvedAppPID: 800,
                resolvedAppName: "Spotify",
                resolvedBundleIdentifier: "com.spotify.client"
            )
        ]

        let engine = CoreAudioEngine(provider: provider, tapController: tapController)
        _ = engine.fetchActiveApps()

        XCTAssertTrue(tapController.activeTaps.isEmpty)

        engine.setVolume(0.4, for: 800)
        XCTAssertEqual(tapController.activeTaps[800], [55])

        engine.setVolume(1.0, for: 800)
        XCTAssertNil(tapController.activeTaps[800])
    }

    @MainActor
    func testMutingAndUnmutingSyncsTapGain() {
        let provider = StubAudioProcessProvider()
        let tapController = SpyTapController()
        provider.processes = [
            RawAudioProcess(
                audioObjectID: 88,
                pid: 900,
                bundleIdentifier: "com.apple.Safari",
                isRunningOutput: true,
                resolvedAppPID: 900,
                resolvedAppName: "Safari",
                resolvedBundleIdentifier: "com.apple.Safari"
            )
        ]

        let engine = CoreAudioEngine(provider: provider, tapController: tapController)
        _ = engine.fetchActiveApps()
        engine.setVolume(0.6, for: 900)
        engine.setMuted(true, for: 900)

        XCTAssertEqual(tapController.syncCalls.last?.volume, 0.0)

        engine.setMuted(false, for: 900)
        XCTAssertEqual(tapController.syncCalls.last?.volume, 0.6)
    }

    @MainActor
    func testTerminatedAppRemovesActiveTap() {
        let provider = StubAudioProcessProvider()
        let tapController = SpyTapController()
        provider.processes = [
            RawAudioProcess(
                audioObjectID: 99,
                pid: 950,
                bundleIdentifier: "com.spotify.client",
                isRunningOutput: true,
                resolvedAppPID: 950,
                resolvedAppName: "Spotify",
                resolvedBundleIdentifier: "com.spotify.client"
            )
        ]

        let engine = CoreAudioEngine(provider: provider, tapController: tapController)
        _ = engine.fetchActiveApps()
        engine.setVolume(0.3, for: 950)
        XCTAssertEqual(tapController.activeTaps[950], [99])

        provider.processes = []
        _ = engine.fetchActiveApps()

        XCTAssertTrue(tapController.removedPIDs.contains(950))
        XCTAssertNil(tapController.activeTaps[950])
    }

    @MainActor
    func testNewHelperProcessUpdatesActiveTapObjectIDs() {
        let provider = StubAudioProcessProvider()
        let tapController = SpyTapController()
        provider.processes = [
            RawAudioProcess(
                audioObjectID: 301,
                pid: 1201,
                bundleIdentifier: "com.google.Chrome",
                isRunningOutput: true,
                resolvedAppPID: 1200,
                resolvedAppName: "Google Chrome",
                resolvedBundleIdentifier: "com.google.Chrome"
            )
        ]

        let engine = CoreAudioEngine(provider: provider, tapController: tapController)
        _ = engine.fetchActiveApps()
        engine.setVolume(0.5, for: 1200)
        XCTAssertEqual(tapController.activeTaps[1200], [301])

        provider.processes.append(
            RawAudioProcess(
                audioObjectID: 302,
                pid: 1202,
                bundleIdentifier: "com.google.Chrome.helper",
                isRunningOutput: true,
                resolvedAppPID: 1200,
                resolvedAppName: "Google Chrome",
                resolvedBundleIdentifier: "com.google.Chrome"
            )
        )
        _ = engine.fetchActiveApps()

        XCTAssertEqual(tapController.activeTaps[1200], [301, 302])
    }
}
