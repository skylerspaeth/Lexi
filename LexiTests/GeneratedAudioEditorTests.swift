//
//  GeneratedAudioEditorTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 10/15/26.
//

import Testing
import Foundation
import AVFoundation
@testable import Lexi_Languages

@MainActor
struct GeneratedAudioEditorTests {
    /// A WAV like the ones the neural voice produces.
    private func makeSpeechLikeWAV(seconds: Double, sampleRate: Int = 22_050) throws -> URL {
        let samples = (0..<Int(seconds * Double(sampleRate))).map { i in
            Float(sin(2 * Double.pi * 440 * Double(i) / Double(sampleRate))) * 0.5
        }
        let url = AudioRecorderService.stagingDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        try WAVEncoder.data(from: samples, sampleRate: sampleRate).write(to: url)
        return url
    }

    @Test func wavEncoderWritesAPlayableFileOfTheRightLength() async throws {
        let url = try makeSpeechLikeWAV(seconds: 1.5)
        defer { try? FileManager.default.removeItem(at: url) }

        let duration = try await AudioClipProcessor.probeDuration(of: url)
        #expect(abs(duration - 1.5) < 0.05)
    }

    @Test func savingAGeneratedTakeCommitsAnM4AClipMarkedAsGenerated() async throws {
        let editor = CardAudioEditor()
        var committed: CardAudioDraft?
        editor.commit = { committed = $0 }

        let url = try makeSpeechLikeWAV(seconds: 2)
        editor.beginGenerated(url: url, duration: 2)
        #expect(editor.stage == .trimming)
        await editor.loadWaveform()

        editor.saveTrim()
        // Encoding happens off the main actor; wait for the commit.
        for _ in 0..<100 where committed == nil { try await Task.sleep(for: .milliseconds(50)) }

        guard case .replaced(let clip) = try #require(committed) else {
            Issue.record("expected a replaced clip")
            return
        }
        defer { try? FileManager.default.removeItem(at: clip.fileURL) }

        #expect(clip.isGenerated)
        #expect(clip.fileURL.pathExtension == "m4a")
        #expect(abs(clip.duration - 2) < 0.1)
        #expect(editor.stage == .idle)
    }

    @Test func aTakeLongerThanTheLimitStartsSelectedAtTheLimit() throws {
        let editor = CardAudioEditor()
        let url = try makeSpeechLikeWAV(seconds: 40)
        defer { try? FileManager.default.removeItem(at: url) }

        editor.beginGenerated(url: url, duration: 40)

        #expect(editor.selection.lowerBound == 0)
        #expect(editor.selection.upperBound == AudioClipLimits.maxDuration)
        editor.tearDown()
    }

    @Test func generatingAgainReplacesThePreviousTake() throws {
        let editor = CardAudioEditor()
        let first = try makeSpeechLikeWAV(seconds: 1)
        let second = try makeSpeechLikeWAV(seconds: 2)
        defer { try? FileManager.default.removeItem(at: second) }

        editor.beginGenerated(url: first, duration: 1)
        editor.beginGenerated(url: second, duration: 2)

        #expect(editor.workingURL == second)
        #expect(editor.workingDuration == 2)
        // The abandoned take's temp file isn't left behind.
        #expect(!FileManager.default.fileExists(atPath: first.path))
        editor.tearDown()
    }

    @Test func generatingWithoutADeckVoiceAsksForOneInsteadOfOpeningTheSheet() {
        let editor = CardAudioEditor()

        editor.showGenerator(offering: [], voice: nil)
        #expect(editor.isShowingVoiceRequiredAlert)
        #expect(!editor.isShowingGenerator)

        // A language this build has no voice for resolves to no voice.
        editor.isShowingVoiceRequiredAlert = false
        editor.showGenerator(offering: [], voice: VoicePack.resolve(languageCode: "tlh", voiceID: nil))
        #expect(editor.isShowingVoiceRequiredAlert)
        #expect(!editor.isShowingGenerator)
    }

    @Test func generatingWithADeckVoiceOpensTheSheetWithThatVoice() {
        let editor = CardAudioEditor()

        editor.showGenerator(offering: .cardFields(front: "привет", back: "", note: ""), voice: VoicePack.voices(forLanguage: "nl").first)

        #expect(editor.isShowingGenerator)
        #expect(!editor.isShowingVoiceRequiredAlert)
        #expect(editor.generatorVoice?.baseLanguage == "nl")
        #expect(editor.generatorOptions.count == 3)
    }

    @Test func cancellingTheTakeDiscardsItsFile() throws {
        let editor = CardAudioEditor()
        let url = try makeSpeechLikeWAV(seconds: 1)

        editor.beginGenerated(url: url, duration: 1)
        editor.cancelTrim()

        #expect(editor.stage == .idle)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}
