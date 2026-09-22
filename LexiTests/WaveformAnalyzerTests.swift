//
//  WaveformAnalyzerTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 9/21/26.
//

import Testing
import Foundation
import AVFoundation
@testable import Lexi_Languages

@MainActor
struct WaveformAnalyzerTests {

    @Test func silenceProducesNearZeroBins() async throws {
        let url = try makeFile(duration: 1.0, amplitude: 0)
        defer { try? FileManager.default.removeItem(at: url) }

        let bins = try await WaveformAnalyzer.amplitudes(ofAudioAt: url, binCount: 50)

        #expect(bins.count == 50)
        #expect(bins.allSatisfy { $0 < 0.001 })
    }

    @Test func aFullScaleToneProducesHighBinsThroughout() async throws {
        let url = try makeFile(duration: 1.0, amplitude: 0.9)
        defer { try? FileManager.default.removeItem(at: url) }

        let bins = try await WaveformAnalyzer.amplitudes(ofAudioAt: url, binCount: 50)

        #expect(bins.count == 50)
        #expect(bins.allSatisfy { $0 > 0.5 })
    }

    @Test func binCountMatchesWhatWasRequested() async throws {
        let url = try makeFile(duration: 2.0, amplitude: 0.5)
        defer { try? FileManager.default.removeItem(at: url) }

        let bins = try await WaveformAnalyzer.amplitudes(ofAudioAt: url, binCount: 200)

        #expect(bins.count == 200)
    }

    @Test func aFileShorterThanTheBinCountStillReturnsBinCountEntries() async throws {
        // 0.01s at 44.1kHz is ~441 frames — far fewer than 500 bins.
        let url = try makeFile(duration: 0.01, amplitude: 0.5)
        defer { try? FileManager.default.removeItem(at: url) }

        let bins = try await WaveformAnalyzer.amplitudes(ofAudioAt: url, binCount: 500)

        #expect(bins.count == 500)
    }

    @Test func anEmptyFileReturnsNoBins() async throws {
        let url = try makeFile(duration: 0, amplitude: 0.5)
        defer { try? FileManager.default.removeItem(at: url) }

        let bins = try await WaveformAnalyzer.amplitudes(ofAudioAt: url, binCount: 50)

        #expect(bins.isEmpty)
    }

    // MARK: - Helpers

    private func makeFile(duration: TimeInterval, amplitude: Float) throws -> URL {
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

        guard frameCount > 0 else { return url }

        guard let buffer = AVAudioPCMBuffer(pcmFormat: audioFormat, frameCapacity: frameCount) else {
            struct BufferCreationFailed: Error {}
            throw BufferCreationFailed()
        }
        buffer.frameLength = frameCount
        if let channelData = buffer.floatChannelData {
            for frame in 0..<Int(frameCount) {
                channelData[0][frame] = Float(sin(2.0 * Double.pi * 440.0 * Double(frame) / sampleRate)) * amplitude
            }
        }
        try file.write(from: buffer)

        return url
    }
}
