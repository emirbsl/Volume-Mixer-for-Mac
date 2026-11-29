import Foundation

/// Arayüzü (ViewModel) gerçek ses donanımından ayıran soyut ses motoru sözleşmesi.
/// Faz 1'de `MockAudioEngine`, Faz 2-3'te ise gerçek CoreAudio motoru bu protokolü uygular.
@MainActor
protocol AudioEngineProtocol: AnyObject {
    var engineDisplayName: String { get }
    var currentOutputDeviceName: String { get }
    var lastErrorMessage: String? { get }
    var onAppsChanged: (() -> Void)? { get set }

    func fetchActiveApps() -> [AudioApp]
    func setVolume(_ volume: Float, for pid: pid_t)
    func setMuted(_ isMuted: Bool, for pid: pid_t)
    func resetAllVolumes()
    func stopAllTaps()
}
