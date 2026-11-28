import Foundation

/// Uygulama bazlı ses musluğu (Process Tap) yaşam döngüsünü yöneten soyut denetleyici sözleşmesi.
@MainActor
protocol AudioTapControllerProtocol: AnyObject {
    func syncTap(for pid: pid_t, processObjectIDs: [UInt32], effectiveVolume: Float) -> String?
    func removeTap(for pid: pid_t)
    func stopAllTaps()
}

/// CoreAudio Process Tap oturumlarını yalnızca gerçekten ihtiyaç duyulduğunda (%100 altı veya susturulduğunda)
/// başlatan ve uygulamalar kapandığında temizleyen somut denetleyici.
@MainActor
final class CoreAudioTapController: AudioTapControllerProtocol {
    private var sessionsByPID: [pid_t: any ActiveTapSessionProtocol] = [:]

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
}
