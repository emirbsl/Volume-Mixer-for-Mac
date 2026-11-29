import CoreAudio
import Foundation

/// Uygulama bazlı ses musluğu (Process Tap) yaşam döngüsünü ve çıkış cihazı geçişlerini yöneten sözleşme.
@MainActor
protocol AudioTapControllerProtocol: AnyObject {
    var currentOutputDeviceName: String { get }
    var onOutputDeviceChanged: (() -> Void)? { get set }

    func syncTap(for pid: pid_t, processObjectIDs: [UInt32], effectiveVolume: Float) -> String?
    func removeTap(for pid: pid_t)
    func stopAllTaps()
    func rebuildActiveTaps() -> String?
}

/// CoreAudio Process Tap oturumlarını yönetir ve varsayılan çıkış cihazı (AirPods / Kulaklık / Hoparlör)
/// değiştiğinde aktif tap'leri debounce ederek kesintisiz biçimde yeni cihaza taşır.
@MainActor
final class CoreAudioTapController: AudioTapControllerProtocol {
    private(set) var currentOutputDeviceName: String = "Sistem Çıkışı"
    var onOutputDeviceChanged: (() -> Void)?

    private var sessionsByPID: [pid_t: any ActiveTapSessionProtocol] = [:]
    private var outputDeviceToken: CoreAudioListenerToken?
    private var lastOutputDeviceUID: String?
    private var rebuildDebounceTask: Task<Void, Never>?

    init() {
        if #available(macOS 14.2, *), let info = AudioTapSession.fetchDefaultOutputDeviceInfo() {
            self.lastOutputDeviceUID = info.uid
            self.currentOutputDeviceName = info.name
        }

        let address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        self.outputDeviceToken = CoreAudioListenerToken(
            objectID: AudioObjectID(kAudioObjectSystemObject),
            address: address,
            queue: .main
        ) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.handleDefaultOutputDeviceChanged()
            }
        }
    }

    func syncTap(for pid: pid_t, processObjectIDs: [UInt32], effectiveVolume: Float) -> String? {
        guard effectiveVolume < 0.999, !processObjectIDs.isEmpty else {
            removeTap(for: pid)
            return nil
        }

        if let existing = sessionsByPID[pid] {
            if Set(existing.processObjectIDs) == Set(processObjectIDs) {
                existing.setTargetVolume(effectiveVolume)
                return nil
            }
            removeTap(for: pid)
        }

        guard #available(macOS 14.2, *) else {
            return "Uygulama bazlı ses kontrolü için macOS 14.2 veya üzeri gerekir."
        }

        do {
            let session = try AudioTapSession(
                appPID: pid,
                processObjectIDs: processObjectIDs,
                initialVolume: effectiveVolume
            )
            sessionsByPID[pid] = session
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func removeTap(for pid: pid_t) {
        sessionsByPID.removeValue(forKey: pid)?.stop()
    }

    func stopAllTaps() {
        for session in sessionsByPID.values {
            session.stop()
        }
        sessionsByPID.removeAll()
    }

    func rebuildActiveTaps() -> String? {
        guard !sessionsByPID.isEmpty else { return nil }

        let snapshots = sessionsByPID.map { (pid: $0.key, ids: $0.value.processObjectIDs, volume: $0.value.currentVolume) }
        stopAllTaps()

        var firstError: String?
        for item in snapshots {
            if let error = syncTap(for: item.pid, processObjectIDs: item.ids, effectiveVolume: item.volume),
               firstError == nil {
                firstError = error
            }
        }
        return firstError
    }

    private func handleDefaultOutputDeviceChanged() {
        rebuildDebounceTask?.cancel()
        rebuildDebounceTask = Task { @MainActor [weak self] in
            // Bluetooth / AirPods geçişlerinde ardışık cihaz olaylarını 150ms birleştir (debounce)
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let self else { return }

            if #available(macOS 14.2, *), let info = AudioTapSession.fetchDefaultOutputDeviceInfo() {
                self.currentOutputDeviceName = info.name
                if info.uid != self.lastOutputDeviceUID {
                    self.lastOutputDeviceUID = info.uid
                    _ = self.rebuildActiveTaps()
                }
            }
            self.onOutputDeviceChanged?()
        }
    }
}
