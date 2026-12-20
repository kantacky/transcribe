import AVFoundation
import Testing

@testable import Core

@Suite struct BufferConverterTests {
    private static func makeSineBuffer(
        sampleRate: Double,
        channels: AVAudioChannelCount = 1,
        frameLength: AVAudioFrameCount
    ) throws -> AVAudioPCMBuffer {
        let format = try #require(
            AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: channels))
        let buffer = try #require(
            AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameLength))
        buffer.frameLength = frameLength
        let channelData = try #require(buffer.floatChannelData)
        for channel in 0..<Int(channels) {
            for frame in 0..<Int(frameLength) {
                channelData[channel][frame] = sin(Float(frame) * 2 * .pi * 440 / Float(sampleRate))
            }
        }
        return buffer
    }

    @Test func returnsSameBufferWhenFormatsMatch() throws {
        let buffer = try Self.makeSineBuffer(sampleRate: 16_000, frameLength: 1_600)

        let converted = try BufferConverter().convertBuffer(buffer, to: buffer.format)

        #expect(converted === buffer)
    }

    @Test func downsamplesToTargetFormat() throws {
        let buffer = try Self.makeSineBuffer(sampleRate: 48_000, frameLength: 4_800)
        let target = try #require(
            AVAudioFormat(
                commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1,
                interleaved: true))

        let converted = try BufferConverter().convertBuffer(buffer, to: target)

        #expect(converted.format == target)
        #expect(converted.frameCapacity == 1_600)
        #expect(converted.frameLength > 0)
        #expect(converted.frameLength <= 1_600)
    }

    @Test func convertsStereoToMono() throws {
        let buffer = try Self.makeSineBuffer(sampleRate: 16_000, channels: 2, frameLength: 1_600)
        let target = try #require(
            AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))

        let converted = try BufferConverter().convertBuffer(buffer, to: target)

        #expect(converted.format == target)
        #expect(converted.frameLength > 0)
    }

    @Test func recreatesConverterWhenTargetFormatChanges() throws {
        let converter = BufferConverter()
        let buffer = try Self.makeSineBuffer(sampleRate: 48_000, frameLength: 4_800)
        let first = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let second = try #require(AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1))

        let firstConverted = try converter.convertBuffer(buffer, to: first)
        let secondConverted = try converter.convertBuffer(buffer, to: second)

        #expect(firstConverted.format == first)
        #expect(firstConverted.frameCapacity == 1_600)
        #expect(secondConverted.format == second)
        #expect(secondConverted.frameCapacity == 2_400)
    }
}
