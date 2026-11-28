import CoreAudio
import XCTest
@testable import VolumeMixer

final class AudioDSPTests: XCTestCase {
    func testPerceptualGainCurve() {
        XCTAssertEqual(AudioDSP.perceptualGain(for: 0.0), 0.0, accuracy: 0.0001)
        XCTAssertEqual(AudioDSP.perceptualGain(for: 0.5), 0.25, accuracy: 0.0001)
        XCTAssertEqual(AudioDSP.perceptualGain(for: 1.0), 1.0, accuracy: 0.0001)
        XCTAssertEqual(AudioDSP.perceptualGain(for: -0.2), 0.0, accuracy: 0.0001)
        XCTAssertEqual(AudioDSP.perceptualGain(for: 1.5), 1.0, accuracy: 0.0001)
    }

    func testProcessInterleavedToInterleavedAttenuatesSamples() {
        var inputSamples: [Float] = [1.0, -1.0, 0.5, -0.5]
        var outputSamples = [Float](repeating: 0, count: 4)
        var currentGain: Float = 0.25

        withInterleavedBufferList(samples: &inputSamples, channels: 2) { inList in
            withInterleavedBufferList(samples: &outputSamples, channels: 2) { outList in
                AudioDSP.process(
                    inputList: inList,
                    outputList: outList,
                    inputBufferOffset: 0,
                    currentGain: &currentGain,
                    targetGain: 0.25
                )
            }
        }

        XCTAssertEqual(outputSamples[0], 0.25, accuracy: 0.0001)
        XCTAssertEqual(outputSamples[1], -0.25, accuracy: 0.0001)
        XCTAssertEqual(outputSamples[2], 0.125, accuracy: 0.0001)
        XCTAssertEqual(outputSamples[3], -0.125, accuracy: 0.0001)
        XCTAssertEqual(currentGain, 0.25, accuracy: 0.0001)
    }

    func testProcessInterleavedToPlanarAttenuatesSamples() {
        var inputSamples: [Float] = [0.8, -0.4, 0.4, -0.2]
        var leftOut = [Float](repeating: 0, count: 2)
        var rightOut = [Float](repeating: 0, count: 2)
        var currentGain: Float = 0.5

        withInterleavedBufferList(samples: &inputSamples, channels: 2) { inList in
            withPlanarStereoBufferList(left: &leftOut, right: &rightOut) { outList in
                AudioDSP.process(
                    inputList: inList,
                    outputList: outList,
                    inputBufferOffset: 0,
                    currentGain: &currentGain,
                    targetGain: 0.5
                )
            }
        }

        XCTAssertEqual(leftOut[0], 0.4, accuracy: 0.0001)
        XCTAssertEqual(leftOut[1], 0.2, accuracy: 0.0001)
        XCTAssertEqual(rightOut[0], -0.2, accuracy: 0.0001)
        XCTAssertEqual(rightOut[1], -0.1, accuracy: 0.0001)
    }

    func testProcessPlanarToInterleavedAttenuatesSamples() {
        var leftIn: [Float] = [1.0, 0.6]
        var rightIn: [Float] = [-1.0, -0.6]
        var outputSamples = [Float](repeating: 0, count: 4)
        var currentGain: Float = 0.5

        withPlanarStereoBufferList(left: &leftIn, right: &rightIn) { inList in
            withInterleavedBufferList(samples: &outputSamples, channels: 2) { outList in
                AudioDSP.process(
                    inputList: inList,
                    outputList: outList,
                    inputBufferOffset: 0,
                    currentGain: &currentGain,
                    targetGain: 0.5
                )
            }
        }

        XCTAssertEqual(outputSamples[0], 0.5, accuracy: 0.0001)
        XCTAssertEqual(outputSamples[1], -0.5, accuracy: 0.0001)
        XCTAssertEqual(outputSamples[2], 0.3, accuracy: 0.0001)
        XCTAssertEqual(outputSamples[3], -0.3, accuracy: 0.0001)
    }

    func testProcessRampsSmoothlyWithoutAbruptJump() {
        let frames = 8
        var inputSamples = [Float](repeating: 1.0, count: frames * 2)
        var outputSamples = [Float](repeating: 0.0, count: frames * 2)
        var currentGain: Float = 1.0

        withInterleavedBufferList(samples: &inputSamples, channels: 2) { inList in
            withInterleavedBufferList(samples: &outputSamples, channels: 2) { outList in
                AudioDSP.process(
                    inputList: inList,
                    outputList: outList,
                    inputBufferOffset: 0,
                    currentGain: &currentGain,
                    targetGain: 0.0
                )
            }
        }

        XCTAssertEqual(outputSamples[0], 1.0, accuracy: 0.0001)
        for frame in 1..<frames {
            XCTAssertLessThan(outputSamples[frame * 2], outputSamples[(frame - 1) * 2])
        }
        XCTAssertEqual(currentGain, 0.0, accuracy: 0.0001)
    }

    func testProcessMutedOutputsExactZeros() {
        var inputSamples: [Float] = [0.9, -0.7, 0.4, -0.2]
        var outputSamples = [Float](repeating: 99.0, count: 4)
        var currentGain: Float = 0.0

        withInterleavedBufferList(samples: &inputSamples, channels: 2) { inList in
            withInterleavedBufferList(samples: &outputSamples, channels: 2) { outList in
                AudioDSP.process(
                    inputList: inList,
                    outputList: outList,
                    inputBufferOffset: 0,
                    currentGain: &currentGain,
                    targetGain: 0.0
                )
            }
        }

        XCTAssertTrue(outputSamples.allSatisfy { $0 == 0.0 })
    }

    // MARK: - Buffer Helpers

    private func withInterleavedBufferList(
        samples: inout [Float],
        channels: UInt32,
        body: (UnsafeMutablePointer<AudioBufferList>) -> Void
    ) {
        let byteSize = UInt32(samples.count * MemoryLayout<Float>.stride)
        samples.withUnsafeMutableBytes { rawBuffer in
            var bufferList = AudioBufferList(
                mNumberBuffers: 1,
                mBuffers: AudioBuffer(
                    mNumberChannels: channels,
                    mDataByteSize: byteSize,
                    mData: rawBuffer.baseAddress
                )
            )
            withUnsafeMutablePointer(to: &bufferList) { pointer in
                body(pointer)
            }
        }
    }

    private func withPlanarStereoBufferList(
        left: inout [Float],
        right: inout [Float],
        body: (UnsafeMutablePointer<AudioBufferList>) -> Void
    ) {
        let leftBytes = UInt32(left.count * MemoryLayout<Float>.stride)
        let rightBytes = UInt32(right.count * MemoryLayout<Float>.stride)

        left.withUnsafeMutableBytes { leftRaw in
            right.withUnsafeMutableBytes { rightRaw in
                let totalBytes = MemoryLayout<AudioBufferList>.size + MemoryLayout<AudioBuffer>.stride
                let rawList = UnsafeMutableRawPointer.allocate(
                    byteCount: totalBytes,
                    alignment: MemoryLayout<AudioBufferList>.alignment
                )
                defer { rawList.deallocate() }

                let listPointer = rawList.assumingMemoryBound(to: AudioBufferList.self)
                listPointer.pointee.mNumberBuffers = 2

                let buffers = UnsafeMutableAudioBufferListPointer(listPointer)
                buffers[0] = AudioBuffer(
                    mNumberChannels: 1,
                    mDataByteSize: leftBytes,
                    mData: leftRaw.baseAddress
                )
                buffers[1] = AudioBuffer(
                    mNumberChannels: 1,
                    mDataByteSize: rightBytes,
                    mData: rightRaw.baseAddress
                )

                body(listPointer)
            }
        }
    }
}
