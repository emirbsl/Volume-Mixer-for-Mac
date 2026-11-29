import CoreAudio
import Foundation
import os

enum AudioTapError: LocalizedError {
    case emptyProcessList
    case defaultOutputDeviceUnavailable(OSStatus)
    case outputDeviceUIDUnavailable(OSStatus)
    case processTapCreationFailed(OSStatus)
    case aggregateDeviceCreationFailed(OSStatus)
    case ioProcCreationFailed(OSStatus)
    case audioDeviceStartFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .emptyProcessList:
            return "Uygulama için ses işlemi bulunamadı."
        case .defaultOutputDeviceUnavailable(let status):
            return "Varsayılan çıkış cihazı bulunamadı (kod: \(status))."
        case .outputDeviceUIDUnavailable(let status):
            return "Çıkış cihazı kimliği okunamadı (kod: \(status))."
        case .processTapCreationFailed(let status):
            return "Ses yakalama izni gerekli (Sistem Ayarları → Gizlilik ve Güvenlik → Sistem Sesi Kaydı, kod: \(status))."
        case .aggregateDeviceCreationFailed(let status):
            return "Sanal ses yönlendirme cihazı oluşturulamadı (kod: \(status))."
        case .ioProcCreationFailed(let status):
            return "Ses işleme geri çağrısı başlatılamadı (kod: \(status))."
        case .audioDeviceStartFailed(let status):
            return "Ses akışı başlatılamadı (kod: \(status))."
        }
    }
}

/// UI iş parçacığı ile gerçek zamanlı ses iş parçacığı arasında kilitsiz (non-blocking)
/// hedef kazanç paylaşımı sağlar.
private final class TapGainState: @unchecked Sendable {
    private let targetGainLock: OSAllocatedUnfairLock<Float>
    var currentGain: Float

    init(initialGain: Float) {
        self.targetGainLock = OSAllocatedUnfairLock(initialState: initialGain)
        self.currentGain = initialGain
    }

    func setTargetGain(_ gain: Float) {
        targetGainLock.withLock { state in
            state = gain
        }
    }

    func readTargetGainNonBlocking() -> Float {
        targetGainLock.withLockIfAvailable { $0 } ?? currentGain
    }
}

/// Aktif bir uygulama ses musluğu oturumu için ortak soyut arayüz.
protocol ActiveTapSessionProtocol: AnyObject {
    var processObjectIDs: [UInt32] { get }
    var currentVolume: Float { get }
    func setTargetVolume(_ volume: Float)
    func stop()
}

/// Tek bir uygulama için `CATapDescription` + Özel Aggregate Device + gerçek zamanlı DSP
/// zincirini kuran ve `deinit` ile güvenle temizleyen oturum sınıfı.
@available(macOS 14.2, *)
final class AudioTapSession: ActiveTapSessionProtocol {
    let appPID: pid_t
    let processObjectIDs: [AudioObjectID]
    private(set) var currentVolume: Float

    private let gainState: TapGainState
    private var tapID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateDeviceID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    private var isStopped = false

    init(appPID: pid_t, processObjectIDs: [AudioObjectID], initialVolume: Float) throws {
        guard !processObjectIDs.isEmpty else {
            throw AudioTapError.emptyProcessList
        }

        let clampedInitial = AudioApp.clamp(initialVolume)
        self.appPID = appPID
        self.processObjectIDs = processObjectIDs
        self.currentVolume = clampedInitial
        self.gainState = TapGainState(initialGain: AudioDSP.perceptualGain(for: clampedInitial))

        let outputDeviceID = try Self.fetchDefaultOutputDeviceID()
        guard let outputDeviceUID = Self.fetchStringProperty(
            selector: kAudioDevicePropertyDeviceUID,
            on: outputDeviceID
        ) else {
            throw AudioTapError.outputDeviceUIDUnavailable(kAudioHardwareUnspecifiedError)
        }
        let tapInputBufferOffset = Self.fetchInputBufferCount(for: outputDeviceID)

        let tapDescription = CATapDescription(stereoMixdownOfProcesses: processObjectIDs)
        tapDescription.uuid = UUID()
        tapDescription.name = "VolumeMixer-\(appPID)"
        tapDescription.isPrivate = true
        // Uygulama yalnızca biz aktif olarak okurken susturulur; Volume Mixer kapanırsa ses anında normale döner.
        tapDescription.muteBehavior = .mutedWhenTapped

        var createdTapID = AudioObjectID(kAudioObjectUnknown)
        let tapStatus = AudioHardwareCreateProcessTap(tapDescription, &createdTapID)
        guard tapStatus == noErr, createdTapID != AudioObjectID(kAudioObjectUnknown) else {
            throw AudioTapError.processTapCreationFailed(tapStatus)
        }
        self.tapID = createdTapID

        let aggregateDescription: [String: Any] = [
            kAudioAggregateDeviceNameKey: "VolumeMixer-Agg-\(appPID)",
            kAudioAggregateDeviceUIDKey: "com.aemirbsl.volumemixer.agg.\(UUID().uuidString)",
            kAudioAggregateDeviceMainSubDeviceKey: outputDeviceUID,
            kAudioAggregateDeviceClockDeviceKey: outputDeviceUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [
                [kAudioSubDeviceUIDKey: outputDeviceUID]
            ],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: tapDescription.uuid.uuidString,
                    kAudioSubTapDriftCompensationKey: true
                ]
            ]
        ]

        var createdAggregateID = AudioObjectID(kAudioObjectUnknown)
        let aggregateStatus = AudioHardwareCreateAggregateDevice(
            aggregateDescription as CFDictionary,
            &createdAggregateID
        )
        guard aggregateStatus == noErr, createdAggregateID != AudioObjectID(kAudioObjectUnknown) else {
            stop()
            throw AudioTapError.aggregateDeviceCreationFailed(aggregateStatus)
        }
        self.aggregateDeviceID = createdAggregateID

        let capturedGainState = self.gainState
        var createdIOProcID: AudioDeviceIOProcID?
        let ioProcStatus = AudioDeviceCreateIOProcIDWithBlock(
            &createdIOProcID,
            createdAggregateID,
            nil
        ) { _, inInputData, _, outOutputData, _ in
            let targetGain = capturedGainState.readTargetGainNonBlocking()
            AudioDSP.process(
                inputList: inInputData,
                outputList: outOutputData,
                inputBufferOffset: tapInputBufferOffset,
                currentGain: &capturedGainState.currentGain,
                targetGain: targetGain
            )
        }

        guard ioProcStatus == noErr, let createdIOProcID else {
            stop()
            throw AudioTapError.ioProcCreationFailed(ioProcStatus)
        }
        self.ioProcID = createdIOProcID

        let startStatus = AudioDeviceStart(createdAggregateID, createdIOProcID)
        guard startStatus == noErr else {
            stop()
            throw AudioTapError.audioDeviceStartFailed(startStatus)
        }
    }

    deinit {
        stop()
    }

    func setTargetVolume(_ volume: Float) {
        let clamped = AudioApp.clamp(volume)
        currentVolume = clamped
        gainState.setTargetGain(AudioDSP.perceptualGain(for: clamped))
    }

    func stop() {
        guard !isStopped else { return }
        isStopped = true

        if let ioProcID, aggregateDeviceID != AudioObjectID(kAudioObjectUnknown) {
            AudioDeviceStop(aggregateDeviceID, ioProcID)
            AudioDeviceDestroyIOProcID(aggregateDeviceID, ioProcID)
            self.ioProcID = nil
        }

        if aggregateDeviceID != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
            aggregateDeviceID = AudioObjectID(kAudioObjectUnknown)
        }

        if tapID != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
    }

    // MARK: - CoreAudio Hardware Helpers

    static func fetchDefaultOutputDeviceInfo() -> (id: AudioObjectID, uid: String, name: String)? {
        guard let deviceID = try? fetchDefaultOutputDeviceID(),
              let uid = fetchStringProperty(selector: kAudioDevicePropertyDeviceUID, on: deviceID) else {
            return nil
        }
        let name = fetchStringProperty(selector: kAudioObjectPropertyName, on: deviceID) ?? "Sistem Çıkışı"
        return (id: deviceID, uid: uid, name: name)
    }

    private static func fetchDefaultOutputDeviceID() throws -> AudioObjectID {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var deviceID = AudioObjectID(kAudioObjectUnknown)
        var dataSize = UInt32(MemoryLayout<AudioObjectID>.stride)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &deviceID
        )

        guard status == noErr, deviceID != AudioObjectID(kAudioObjectUnknown) else {
            throw AudioTapError.defaultOutputDeviceUnavailable(status)
        }
        return deviceID
    }

    private static func fetchStringProperty(
        selector: AudioObjectPropertySelector,
        on objectID: AudioObjectID
    ) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var stringRef: Unmanaged<CFString>?
        var dataSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &stringRef) { pointer in
            AudioObjectGetPropertyData(objectID, &address, 0, nil, &dataSize, pointer)
        }

        guard status == noErr, let retained = stringRef?.takeRetainedValue() else {
            return nil
        }
        let value = retained as String
        return value.isEmpty ? nil : value
    }

    private static func fetchInputBufferCount(for deviceID: AudioObjectID) -> Int {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        let sizeStatus = AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &dataSize)
        guard sizeStatus == noErr, dataSize >= UInt32(MemoryLayout<AudioBufferList>.size) else {
            return 0
        }

        let rawPointer = UnsafeMutableRawPointer.allocate(
            byteCount: Int(dataSize),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawPointer.deallocate() }

        let bufferList = rawPointer.assumingMemoryBound(to: AudioBufferList.self)
        let dataStatus = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, bufferList)
        guard dataStatus == noErr else { return 0 }

        return Int(bufferList.pointee.mNumberBuffers)
    }
}
