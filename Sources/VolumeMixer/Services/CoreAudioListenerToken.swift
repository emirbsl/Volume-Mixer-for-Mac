import CoreAudio
import Foundation

/// CoreAudio özellik dinleyicisini RAII (Resource Acquisition Is Initialization) kalıbıyla sarmalar.
/// Nesne bellekten silindiğinde (`deinit`) dinleyiciyi sistemden otomatik olarak kaldırır.
final class CoreAudioListenerToken {
    private let objectID: AudioObjectID
    private var address: AudioObjectPropertyAddress
    private let queue: DispatchQueue
    private let block: AudioObjectPropertyListenerBlock

    init?(
        objectID: AudioObjectID,
        address: AudioObjectPropertyAddress,
        queue: DispatchQueue = .main,
        block: @escaping AudioObjectPropertyListenerBlock
    ) {
        var mutableAddress = address
        let status = AudioObjectAddPropertyListenerBlock(objectID, &mutableAddress, queue, block)
        guard status == noErr else { return nil }

        self.objectID = objectID
        self.address = address
        self.queue = queue
        self.block = block
    }

    deinit {
        AudioObjectRemovePropertyListenerBlock(objectID, &address, queue, block)
    }
}
