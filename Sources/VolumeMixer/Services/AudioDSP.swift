import CoreAudio
import Foundation

/// Gerçek zamanlı ses iş parçacığında (Real-Time Audio Thread) çalışan,
/// bellek ayırmayan (allocation-free) ve kilitsiz (lock-free) DSP işlemcisi.
enum AudioDSP {
    /// İnsan kulağının logaritmik ses algısına (Weber-Fechner yasası) uygun
    /// karesel kazanç eğrisi: %50 slider -> 0.25 genlik.
    static func perceptualGain(for volume: Float) -> Float {
        let clamped = min(max(volume, 0.0), 1.0)
        return clamped * clamped
    }

    /// Tap'ten gelen sesi `currentGain -> targetGain` arasında yumuşak geçişle
    /// (linear ramp / de-zippering) çarpar ve çıkış tamponuna yazar.
    static func process(
        inputList: UnsafePointer<AudioBufferList>,
        outputList: UnsafeMutablePointer<AudioBufferList>,
        inputBufferOffset: Int,
        currentGain: inout Float,
        targetGain: Float
    ) {
        let inBuffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inputList))
        let outBuffers = UnsafeMutableAudioBufferListPointer(outputList)

        guard inputBufferOffset >= 0, inputBufferOffset < inBuffers.count else {
            zeroOutputBuffers(outBuffers)
            currentGain = targetGain
            return
        }

        let firstIn = inBuffers[inputBufferOffset]
        let firstInChannels = Int(firstIn.mNumberChannels)
        guard firstInChannels > 0, let firstInData = firstIn.mData else {
            zeroOutputBuffers(outBuffers)
            currentGain = targetGain
            return
        }

        let isInputInterleaved = firstInChannels >= 2
        let floatStride = MemoryLayout<Float>.stride

        let frameCount: Int
        let inLeftPtr: UnsafePointer<Float>
        let inRightPtr: UnsafePointer<Float>
        let inChannelStride: Int

        if isInputInterleaved {
            frameCount = Int(firstIn.mDataByteSize) / (floatStride * firstInChannels)
            let base = UnsafePointer<Float>(firstInData.assumingMemoryBound(to: Float.self))
            inLeftPtr = base
            inRightPtr = base.advanced(by: 1)
            inChannelStride = firstInChannels
        } else {
            let leftFrames = Int(firstIn.mDataByteSize) / floatStride
            let leftBase = UnsafePointer<Float>(firstInData.assumingMemoryBound(to: Float.self))

            if inputBufferOffset + 1 < inBuffers.count,
               let rightData = inBuffers[inputBufferOffset + 1].mData,
               inBuffers[inputBufferOffset + 1].mNumberChannels >= 1 {
                let rightFrames = Int(inBuffers[inputBufferOffset + 1].mDataByteSize) / floatStride
                frameCount = min(leftFrames, rightFrames)
                inLeftPtr = leftBase
                inRightPtr = UnsafePointer<Float>(rightData.assumingMemoryBound(to: Float.self))
            } else {
                // Mono giriş varsa sol kanalı sağa kopyala
                frameCount = leftFrames
                inLeftPtr = leftBase
                inRightPtr = leftBase
            }
            inChannelStride = 1
        }

        guard frameCount > 0, !outBuffers.isEmpty else {
            zeroOutputBuffers(outBuffers)
            currentGain = targetGain
            return
        }

        let startGain = currentGain
        let gainStep = (targetGain - startGain) / Float(frameCount)

        if outBuffers.count == 1 && outBuffers[0].mNumberChannels >= 2 {
            let outChannels = Int(outBuffers[0].mNumberChannels)
            let outCapacity = Int(outBuffers[0].mDataByteSize) / (floatStride * outChannels)
            guard let outData = outBuffers[0].mData else {
                currentGain = targetGain
                return
            }
            let outPtr = outData.assumingMemoryBound(to: Float.self)
            let framesToWrite = min(frameCount, outCapacity)

            for frame in 0..<framesToWrite {
                let gain = startGain + gainStep * Float(frame)
                let inIndex = frame * inChannelStride
                let outIndex = frame * outChannels
                outPtr[outIndex] = inLeftPtr[inIndex] * gain
                outPtr[outIndex + 1] = inRightPtr[inIndex] * gain
                for extraChannel in 2..<outChannels {
                    outPtr[outIndex + extraChannel] = 0
                }
            }

            for frame in framesToWrite..<outCapacity {
                let outIndex = frame * outChannels
                for channel in 0..<outChannels {
                    outPtr[outIndex + channel] = 0
                }
            }
        } else if outBuffers.count >= 2 && outBuffers[0].mNumberChannels == 1 {
            let leftOut = outBuffers[0]
            let rightOut = outBuffers[1]
            let leftCap = Int(leftOut.mDataByteSize) / floatStride
            let rightCap = Int(rightOut.mDataByteSize) / floatStride
            let outCapacity = min(leftCap, rightCap)

            if let leftData = leftOut.mData, let rightData = rightOut.mData {
                let leftOutPtr = leftData.assumingMemoryBound(to: Float.self)
                let rightOutPtr = rightData.assumingMemoryBound(to: Float.self)
                let framesToWrite = min(frameCount, outCapacity)

                for frame in 0..<framesToWrite {
                    let gain = startGain + gainStep * Float(frame)
                    let inIndex = frame * inChannelStride
                    leftOutPtr[frame] = inLeftPtr[inIndex] * gain
                    rightOutPtr[frame] = inRightPtr[inIndex] * gain
                }

                for frame in framesToWrite..<leftCap {
                    leftOutPtr[frame] = 0
                }
                for frame in framesToWrite..<rightCap {
                    rightOutPtr[frame] = 0
                }
            }

            for extraBuffer in 2..<outBuffers.count {
                zeroBuffer(outBuffers[extraBuffer])
            }
        } else if outBuffers.count == 1 && outBuffers[0].mNumberChannels == 1 {
            let outCapacity = Int(outBuffers[0].mDataByteSize) / floatStride
            if let outData = outBuffers[0].mData {
                let outPtr = outData.assumingMemoryBound(to: Float.self)
                let framesToWrite = min(frameCount, outCapacity)

                for frame in 0..<framesToWrite {
                    let gain = startGain + gainStep * Float(frame)
                    let inIndex = frame * inChannelStride
                    outPtr[frame] = 0.5 * (inLeftPtr[inIndex] + inRightPtr[inIndex]) * gain
                }

                for frame in framesToWrite..<outCapacity {
                    outPtr[frame] = 0
                }
            }
        } else {
            zeroOutputBuffers(outBuffers)
        }

        currentGain = targetGain
    }

    private static func zeroOutputBuffers(_ buffers: UnsafeMutableAudioBufferListPointer) {
        for index in 0..<buffers.count {
            zeroBuffer(buffers[index])
        }
    }

    private static func zeroBuffer(_ buffer: AudioBuffer) {
        guard let data = buffer.mData, buffer.mDataByteSize > 0 else { return }
        memset(data, 0, Int(buffer.mDataByteSize))
    }
}
