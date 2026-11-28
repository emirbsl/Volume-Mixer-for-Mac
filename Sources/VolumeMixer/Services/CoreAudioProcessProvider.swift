import AppKit
import CoreAudio
import Darwin
import Foundation

/// CoreAudio sisteminden okunan tekil bir işlem (Process / Helper) kaydı.
struct RawAudioProcess: Sendable, Equatable {
    let audioObjectID: UInt32
    let pid: pid_t
    let bundleIdentifier: String?
    let isRunningOutput: Bool
    let resolvedAppPID: pid_t
    let resolvedAppName: String
    let resolvedBundleIdentifier: String
}

/// İşletim sisteminden ham ses işlemlerini okuyan soyut sağlayıcı sözleşmesi.
@MainActor
protocol AudioProcessProviderProtocol: AnyObject {
    var onProcessesChanged: (() -> Void)? { get set }

    func fetchRawAudioProcesses() -> [RawAudioProcess]
    func startObserving()
    func stopObserving()
}

/// macOS CoreAudio Process Object API'si üzerinden ses üreten uygulamaları keşfeder.
/// Chrome Helper, Safari WebKit gibi alt işlemleri ana kullanıcı uygulamasına bağlar.
@MainActor
final class CoreAudioProcessProvider: AudioProcessProviderProtocol {
    var onProcessesChanged: (() -> Void)?

    private var processListToken: CoreAudioListenerToken?
    private var processStateTokens: [AudioObjectID: [CoreAudioListenerToken]] = [:]
    private var terminateObserver: NSObjectProtocol?

    func fetchRawAudioProcesses() -> [RawAudioProcess] {
        let objectIDs = fetchProcessObjectIDs()
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let runningApps = NSWorkspace.shared.runningApplications

        var results: [RawAudioProcess] = []
        results.reserveCapacity(objectIDs.count)

        var activeObjectIDs = Set<AudioObjectID>()

        for objectID in objectIDs {
            guard let pid = readPID(for: objectID), pid > 0, pid != ownPID else {
                continue
            }

            let rawBundleID = readBundleIdentifier(for: objectID)
            let isRunningOutput = readIsRunningOutput(for: objectID)

            guard let resolvedApp = resolveUserFacingApp(
                for: pid,
                rawBundleID: rawBundleID,
                runningApps: runningApps
            ) else {
                continue
            }

            activeObjectIDs.insert(objectID)

            let resolvedBundle = resolvedApp.bundleIdentifier ?? rawBundleID ?? "pid.\(resolvedApp.processIdentifier)"
            let fallbackName = resolvedBundle.split(separator: ".").last.map(String.init) ?? "Uygulama"
            let resolvedName = resolvedApp.localizedName ?? fallbackName

            results.append(
                RawAudioProcess(
                    audioObjectID: objectID,
                    pid: pid,
                    bundleIdentifier: rawBundleID,
                    isRunningOutput: isRunningOutput,
                    resolvedAppPID: resolvedApp.processIdentifier,
                    resolvedAppName: resolvedName,
                    resolvedBundleIdentifier: resolvedBundle
                )
            )
        }

        syncOutputListeners(for: activeObjectIDs)
        return results
    }

    func startObserving() {
        stopObserving()

        let listAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        processListToken = CoreAudioListenerToken(
            objectID: AudioObjectID(kAudioObjectSystemObject),
            address: listAddress,
            queue: .main
        ) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.onProcessesChanged?()
            }
        }

        terminateObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.onProcessesChanged?()
            }
        }
    }

    func stopObserving() {
        processListToken = nil
        processStateTokens.removeAll()

        if let terminateObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(terminateObserver)
            self.terminateObserver = nil
        }
    }

    // MARK: - CoreAudio Property Readers

    private func fetchProcessObjectIDs() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        let sizeStatus = AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize
        )
        guard sizeStatus == noErr, dataSize > 0 else { return [] }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.stride
        var objectIDs = [AudioObjectID](repeating: AudioObjectID(kAudioObjectUnknown), count: count)

        let dataStatus = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &objectIDs
        )
        guard dataStatus == noErr else { return [] }

        return objectIDs.filter { $0 != AudioObjectID(kAudioObjectUnknown) }
    }

    private func readPID(for objectID: AudioObjectID) -> pid_t? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var pid: pid_t = 0
        var dataSize = UInt32(MemoryLayout<pid_t>.stride)
        let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &dataSize, &pid)
        return status == noErr ? pid : nil
    }

    private func readBundleIdentifier(for objectID: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyBundleID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var cfStringRef: Unmanaged<CFString>?
        var dataSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &cfStringRef) { pointer in
            AudioObjectGetPropertyData(objectID, &address, 0, nil, &dataSize, pointer)
        }

        guard status == noErr, let retainedString = cfStringRef?.takeRetainedValue() else {
            return nil
        }

        let value = retainedString as String
        return value.isEmpty ? nil : value
    }

    private func readIsRunningOutput(for objectID: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyIsRunningOutput,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var isRunning: UInt32 = 0
        var dataSize = UInt32(MemoryLayout<UInt32>.stride)
        let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &dataSize, &isRunning)
        return status == noErr && isRunning != 0
    }

    // MARK: - Process Tree & Helper Resolution

    private func resolveUserFacingApp(
        for pid: pid_t,
        rawBundleID: String?,
        runningApps: [NSRunningApplication]
    ) -> NSRunningApplication? {
        if let directApp = NSRunningApplication(processIdentifier: pid) {
            if directApp.activationPolicy == .regular {
                return directApp
            }

            // Örneğin Google Chrome.app/.../Helpers/Google Chrome Helper.app -> en dıştaki .app paketi
            if let bundleURL = directApp.bundleURL,
               let outerAppURL = outermostAppBundleURL(from: bundleURL),
               let outerApp = runningApps.first(where: {
                   $0.activationPolicy == .regular &&
                   $0.bundleURL?.standardizedFileURL == outerAppURL.standardizedFileURL
               }) {
                return outerApp
            }
        }

        // İşlem ağacında yukarı doğru (Parent PID) yürüyerek ana uygulamayı bul
        var currentPID = pid
        var visited = Set<pid_t>()

        for _ in 0..<6 {
            guard currentPID > 1, !visited.contains(currentPID) else { break }
            visited.insert(currentPID)

            guard let parentPID = parentProcessID(of: currentPID), parentPID > 1 else {
                break
            }

            if let parentApp = NSRunningApplication(processIdentifier: parentPID),
               parentApp.activationPolicy == .regular {
                return parentApp
            }

            currentPID = parentPID
        }

        // macOS'ta Safari sesleri com.apple.WebKit.GPU / WebContent XPC işleminden gelir
        if let rawBundleID, rawBundleID.hasPrefix("com.apple.WebKit") {
            return runningApps.first(where: {
                $0.activationPolicy == .regular && $0.bundleIdentifier == "com.apple.Safari"
            })
        }

        return nil
    }

    private func outermostAppBundleURL(from url: URL) -> URL? {
        let components = url.pathComponents
        guard let firstAppIndex = components.firstIndex(where: { $0.hasSuffix(".app") }) else {
            return nil
        }

        let prefixComponents = Array(components.prefix(through: firstAppIndex))
        return NSURL.fileURL(withPathComponents: prefixComponents)
    }

    private func parentProcessID(of pid: pid_t) -> pid_t? {
        var bsdInfo = proc_bsdinfo()
        let expectedSize = Int32(MemoryLayout<proc_bsdinfo>.stride)
        let actualSize = Darwin.proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, expectedSize)
        guard actualSize == expectedSize else { return nil }
        return pid_t(bsdInfo.pbi_ppid)
    }

    private func syncOutputListeners(for activeObjectIDs: Set<AudioObjectID>) {
        // Artık sistemde olmayan işlemlerin dinleyicilerini temizle
        for existingID in processStateTokens.keys where !activeObjectIDs.contains(existingID) {
            processStateTokens.removeValue(forKey: existingID)
        }

        let selectors: [AudioObjectPropertySelector] = [
            kAudioProcessPropertyIsRunningOutput,
            kAudioProcessPropertyIsRunning
        ]

        for objectID in activeObjectIDs where processStateTokens[objectID] == nil {
            let tokens = selectors.compactMap { selector -> CoreAudioListenerToken? in
                let address = AudioObjectPropertyAddress(
                    mSelector: selector,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                return CoreAudioListenerToken(
                    objectID: objectID,
                    address: address,
                    queue: .main
                ) { [weak self] _, _ in
                    Task { @MainActor [weak self] in
                        self?.onProcessesChanged?()
                    }
                }
            }
            if !tokens.isEmpty {
                processStateTokens[objectID] = tokens
            }
        }
    }
}
