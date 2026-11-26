import XCTest
@testable import VolumeMixer

final class MixerViewModelTests: XCTestCase {
    @MainActor
    func testInitialMockAppsLoadCorrectly() {
        let engine = MockAudioEngine()
        let viewModel = MixerViewModel(engine: engine)

        XCTAssertEqual(viewModel.apps.count, 4)
        XCTAssertEqual(viewModel.apps.map(\.name), ["Spotify", "Safari", "Discord", "Zoom"])
        XCTAssertEqual(viewModel.apps.map(\.displayPercentage), [80, 45, 100, 0])
    }

    @MainActor
    func testUpdateVolumeClampsOutOfRangeValues() {
        let engine = MockAudioEngine()
        let viewModel = MixerViewModel(engine: engine)
        let spotifyPID: pid_t = 1001

        viewModel.updateVolume(for: spotifyPID, to: -0.5)
        XCTAssertEqual(viewModel.apps.first(where: { $0.id == spotifyPID })?.effectiveVolume, 0.0)
        XCTAssertEqual(viewModel.apps.first(where: { $0.id == spotifyPID })?.displayPercentage, 0)
        XCTAssertEqual(viewModel.apps.first(where: { $0.id == spotifyPID })?.isMuted, true)

        viewModel.updateVolume(for: spotifyPID, to: 1.8)
        XCTAssertEqual(viewModel.apps.first(where: { $0.id == spotifyPID })?.effectiveVolume, 1.0)
        XCTAssertEqual(viewModel.apps.first(where: { $0.id == spotifyPID })?.displayPercentage, 100)
        XCTAssertEqual(viewModel.apps.first(where: { $0.id == spotifyPID })?.isMuted, false)
    }

    @MainActor
    func testToggleMuteSilencesAndRestoresPreviousVolume() {
        let engine = MockAudioEngine()
        let viewModel = MixerViewModel(engine: engine)
        let safariPID: pid_t = 1002

        // Başlangıçta Safari %45
        XCTAssertEqual(viewModel.apps.first(where: { $0.id == safariPID })?.displayPercentage, 45)

        // Sustur -> %0 olmalı
        viewModel.toggleMute(for: safariPID)
        let mutedSafari = viewModel.apps.first(where: { $0.id == safariPID })
        XCTAssertEqual(mutedSafari?.isMuted, true)
        XCTAssertEqual(mutedSafari?.effectiveVolume, 0.0)
        XCTAssertEqual(mutedSafari?.displayPercentage, 0)

        // Sesi tekrar aç -> %45'e dönmeli
        viewModel.toggleMute(for: safariPID)
        let unmutedSafari = viewModel.apps.first(where: { $0.id == safariPID })
        XCTAssertEqual(unmutedSafari?.isMuted, false)
        XCTAssertEqual(unmutedSafari?.displayPercentage, 45)
    }

    @MainActor
    func testResetAllVolumesRestoresEverythingTo100Percent() {
        let engine = MockAudioEngine()
        let viewModel = MixerViewModel(engine: engine)

        viewModel.resetAllVolumes()

        for app in viewModel.apps {
            XCTAssertFalse(app.isMuted)
            XCTAssertEqual(app.effectiveVolume, 1.0)
            XCTAssertEqual(app.displayPercentage, 100)
        }
    }
}
