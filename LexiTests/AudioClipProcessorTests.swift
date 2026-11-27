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

    @Test(arguments: [(44_100.0, 96_000), (24_000.0, 64_000), (22_050.0, 64_000)])
    func generatedSpeechIsStoredAsAACAtTheBestBitrateForItsSampleRate(sampleRate: Double, bitRate: Int) async throws {
        let url = try makeSineWaveFile(duration: 3.0, sampleRate: sampleRate)
        defer { try? FileManager.default.removeItem(at: url) }

        let trimmed = try await AudioClipProcessor.trim(sourceURL: url, range: 0.5...2.5, isGenerated: true)
        defer { try? FileManager.default.removeItem(at: trimmed.url) }

        #expect(trimmed.url.pathExtension == "m4a")
        #expect(abs(trimmed.duration - 2.0) < 0.001)

        let stored = try AVAudioFile(forReading: trimmed.url)
        #expect(stored.fileFormat.settings[AVFormatIDKey] as? UInt32 == kAudioFormatMPEG4AAC)
        #expect(stored.fileFormat.sampleRate == sampleRate)
        #expect(stored.length == AVAudioFramePosition(2 * sampleRate))

        // A steady tone needs fewer bits than speech, so the ceiling is what's checked.
        let size = try #require(try trimmed.url.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        #expect(Double(size) < Double(bitRate) / 8 * 2 * 1.2 + 4_096)
    }

    // MARK: - Helpers

    /// A silent-format-agnostic 440Hz tone, written uncompressed so the test
    /// doesn't depend on the AAC encoder to produce its input fixture.
    private func makeSineWaveFile(duration: TimeInterval, sampleRate: Double = 44_100) throws -> URL {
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
