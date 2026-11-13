//
//  AudioClipProcessorTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 9/21/26.
//

import Testing
import Foundation
import AVFoundation
@testable import Lexi_Languages

@MainActor
struct AudioClipProcessorTests {

    @Test func importingAPlayableFileSucceedsAndReportsItsDuration() async throws {
        let url = try makeSineWaveFile(duration: 2.0)
        defer { try? FileManager.default.removeItem(at: url) }

        let result = try await AudioClipProcessor.importFile(from: url)
        defer { try? FileManager.default.removeItem(at: result.url) }

        #expect(abs(result.duration - 2.0) < 0.05)
        #expect(FileManager.default.fileExists(atPath: result.url.path))
    }

    @Test func importingAnUnsupportedFileThrowsUnsupportedFormat() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try Data("not audio".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        await #expect(throws: AudioClipProcessor.Failure.self) {
            try await AudioClipProcessor.importFile(from: url)
        }
    }

    @Test func importingAMissingFileThrows() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")

        await #expect(throws: (any Error).self) {
            try await AudioClipProcessor.importFile(from: url)
        }
    }

    @Test func trimmingProducesAClipOfTheRequestedDuration() async throws {
        let url = try makeSineWaveFile(duration: 3.0)
        defer { try? FileManager.default.removeItem(at: url) }

        let trimmed = try await AudioClipProcessor.trim(sourceURL: url, range: 0.5...1.5)
        defer { try? FileManager.default.removeItem(at: trimmed.url) }

        #expect(abs(trimmed.duration - 1.0) < 0.05)

        let trimmedAsset = AVURLAsset(url: trimmed.url)
        let actualDuration = try await trimmedAsset.load(.duration).seconds
        #expect(abs(actualDuration - 1.0) < 0.1)
    }

    @Test func losslessTrimKeepsTheSamplesExactly() async throws {
        let url = try makeSineWaveFile(duration: 3.0)
        defer { try? FileManager.default.removeItem(at: url) }

        let trimmed = try await AudioClipProcessor.trim(sourceURL: url, range: 0.5...1.5, lossless: true)
        defer { try? FileManager.default.removeItem(at: trimmed.url) }

        #expect(trimmed.url.pathExtension == "m4a")
        #expect(abs(trimmed.duration - 1.0) < 0.001)

        let stored = try AVAudioFile(forReading: trimmed.url)
        #expect(stored.fileFormat.settings[AVFormatIDKey] as? UInt32 == kAudioFormatAppleLossless)
        #expect(stored.length == 44_100)

        // Sample for sample the same as the source's second half-second on.
        let source = try AVAudioFile(forReading: url)
        source.framePosition = 22_050
        let expected = try readAll(of: source, frames: 44_100)
        let actual = try readAll(of: stored, frames: 44_100)

        #expect(expected.count == 44_100)
        #expect(actual.count == 44_100)
        // Apple Lossless stores 16 bits, so equal to within one 16-bit step.
        let worst = zip(expected, actual).map { abs($0 - $1) }.max() ?? 0
        #expect(worst <= 1.0 / 32_768 + 1e-6)
    }

    // MARK: - Helpers

    /// The next `frames` samples of the first channel. A single read can
    /// return fewer frames than asked for, so this reads until it has them.
    private func readAll(of file: AVAudioFile, frames: Int) throws -> [Float] {
        var samples: [Float] = []
        while samples.count < frames {
            let wanted = AVAudioFrameCount(frames - samples.count)
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: wanted)!
            try file.read(into: buffer, frameCount: wanted)
            guard buffer.frameLength > 0 else { break }
            samples.append(contentsOf: UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        }
        return samples
    }

    /// A silent-format-agnostic 440Hz tone, written uncompressed so the test
    /// doesn't depend on the AAC encoder to produce its input fixture.
    private func makeSineWaveFile(duration: TimeInterval) throws -> URL {
        let sampleRate = 44_100.0
        guard let audioFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
            struct FormatCreationFailed: Error {}
            throw FormatCreationFailed()
        }
        let frameCount = AVAudioFrameCount(duration * sampleRate)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".caf")

        let file = try AVAudioFile(
            forWriting: url,
            settings: audioFormat.settings,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )

        guard let buffer = AVAudioPCMBuffer(pcmFormat: audioFormat, frameCapacity: frameCount) else {
            struct BufferCreationFailed: Error {}
            throw BufferCreationFailed()
        }
        buffer.frameLength = frameCount
        if let channelData = buffer.floatChannelData {
            for frame in 0..<Int(frameCount) {
                channelData[0][frame] = Float(sin(2.0 * Double.pi * 440.0 * Double(frame) / sampleRate)) * 0.5
            }
        }
        try file.write(from: buffer)

        return url
    }
}
