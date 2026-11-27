//
//  CardAudioEditor.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/23/26.
//

import AVFoundation
import Observation
import UIKit

/// The state and logic behind the inline audio controls in a card form's
/// Media section — recording, importing a file, and trimming — so the
/// section itself is just rows. It replaced a nested "voice editor" sheet
/// (a modal launched from inside the Add Card / Edit Card modal, which
/// looked and behaved badly).
///
/// Every change lands in the form's `CardMediaDraft` through `commit`; there
/// is no separate Done step except while trimming, which works on a
/// disposable copy until the user saves it.
@MainActor
@Observable
final class CardAudioEditor {
    enum Stage: Equatable {
        case idle
        case recording
        case trimming
    }

    enum Alert {
        case permissionDenied
        case unsupportedFormat
        case processingFailed
    }

    private(set) var stage: Stage = .idle
    let recorder = AudioRecorderService()
    let playback = AudioPlaybackService()
    var isShowingFileImporter = false
    var isConfirmingRemoval = false
    /// Whether the "generate audio" sheet is up, and the card text it offers
    /// to say. The card form passes its fields in when the sheet is opened.
    var isShowingGenerator = false
    private(set) var generatorOptions: [SpeechTextOption] = []
    private(set) var generatorVoice: VoicePack?
    private(set) var generatorSpeed = 1.0
    /// Shown instead of the sheet when the card's deck has no voice language.
    var isShowingVoiceRequiredAlert = false
    var alert: Alert?
    private(set) var isProcessing = false

    // Trimming: always a disposable temp copy, never the draft's own file.
    private(set) var workingURL: URL?
    private(set) var workingDuration: TimeInterval = 0
    private(set) var waveformBins: [Float] = []
    var selection: ClosedRange<TimeInterval> = 0...0
    private var workingIsOwnFormat = false
    /// A just-finished recording: the working file *is* the new clip, so an
    /// untouched selection commits it rather than leaving the card alone.
    private var workingIsNewRecording = false
    private var workingOriginalFileName: String?
    /// Whether the clip being worked on was synthesized, carried through to
    /// the clip that gets committed.
    private var workingIsGenerated = false

    /// Applies a change to the card's staged audio. Set by
    /// `cardAudioEditor(_:draft:)`.
    @ObservationIgnored var commit: (CardAudioDraft) -> Void = { _ in }

    private let clipID = UUID()
    private let previewID = UUID()

    var canTrim: Bool {
        selection.lowerBound > 0.05 || selection.upperBound < workingDuration - 0.05
    }

    var selectionIsTooLong: Bool {
        selection.upperBound - selection.lowerBound > AudioClipLimits.maxDuration + 0.05
    }

    var canSaveTrim: Bool {
        !isProcessing && !waveformBins.isEmpty && !selectionIsTooLong
    }

    /// The inline controls sit below the text fields, so a keyboard left up
    /// would cover the recording/trim rows.
    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    // MARK: - Playback

    func togglePlayback(of data: Data?) {
        if playback.isPlaying {
            playback.stop()
        } else if let data {
            playback.play(data, id: clipID)
        }
    }

    // MARK: - Generating

    /// Opens the generate sheet, speaking in the deck's voice. A deck with
    /// none gets an alert pointing at deck settings instead.
    func showGenerator(offering options: [SpeechTextOption], voice: VoicePack?, speed: Double = 1) {
        guard stage == .idle else { return }
        dismissKeyboard()
        playback.stop()

        guard let voice else {
            isShowingVoiceRequiredAlert = true
            return
        }
        generatorOptions = options
        generatorVoice = voice
        generatorSpeed = speed
        isShowingGenerator = true
    }

    // MARK: - Recording

    func startRecording() {
        guard stage == .idle else { return }
        dismissKeyboard()
        playback.stop()
        recorder.onFinish = { [weak self] in self?.recordingFinished() }

        Task {
            do {
                _ = try await recorder.start()
                stage = .recording
            } catch AudioRecorderService.Failure.permissionDenied {
                alert = .permissionDenied
            } catch {
                alert = .processingFailed
            }
        }
    }

    private func recordingFinished() {
        guard stage == .recording else { return }
        stage = .idle

        guard let url = recorder.currentFileURL else { return }
        guard recorder.elapsed > 0 else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        // Metering can overshoot the auto-stop by a frame or two.
        let duration = min(recorder.elapsed, AudioClipLimits.maxDuration)
        // Straight into the trim step; Cancel there discards the take.
        startWorking(
            url: url,
            duration: duration,
            isOwnFormat: true,
            originalFileName: nil,
            selection: 0...duration,
            isNewRecording: true
        )
    }

    // MARK: - Importing

    func handlePickedFile(_ result: Result<URL, Error>) {
        guard case .success(let pickedURL) = result, stage != .recording else { return }
        let pickedName = pickedURL.lastPathComponent
        playback.stop()
        isProcessing = true

        Task {
            defer { isProcessing = false }
            do {
                let imported = try await AudioClipProcessor.importFile(from: pickedURL)

                if imported.duration <= AudioClipLimits.maxDuration + 0.05 {
                    // Fits as-is: normalize to our one stored format and
                    // commit straight away (it can still be trimmed later).
                    let normalized = try await AudioClipProcessor.trim(sourceURL: imported.url, range: 0...imported.duration)
                    try? FileManager.default.removeItem(at: imported.url)
                    discardWorking()
                    commit(.replaced(StagedAudioClip(
                        fileURL: normalized.url,
                        duration: normalized.duration,
                        originalFileName: pickedName
                    )))
                } else {
                    // Too long to keep: has to be trimmed down first.
                    discardWorking()
                    startWorking(
                        url: imported.url,
                        duration: imported.duration,
                        isOwnFormat: false,
                        originalFileName: pickedName,
                        selection: 0...AudioClipLimits.maxDuration
                    )
                }
            } catch AudioClipProcessor.Failure.exportFailed {
                alert = .processingFailed
            } catch {
                alert = .unsupportedFormat
            }
        }
    }

    // MARK: - Trimming

    /// Opens an existing clip's bytes for trimming, on a temp copy.
    func beginTrimming(data: Data, duration: TimeInterval?, originalFileName: String?, isGenerated: Bool = false) {
        guard stage == .idle else { return }
        dismissKeyboard()
        playback.stop()

        let url = AudioRecorderService.stagingDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        guard (try? data.write(to: url)) != nil else { return }

        let length = duration ?? 0
        startWorking(
            url: url,
            duration: length,
            isOwnFormat: true,
            originalFileName: originalFileName,
            selection: 0...length,
            isGenerated: isGenerated
        )
    }

    /// Opens freshly synthesized speech (a temp file in any format the
    /// system can play) in the same trim step a recording gets. Replaces
    /// whatever was being worked on, so generating again swaps the take.
    func beginGenerated(url: URL, duration: TimeInterval) {
        playback.stop()
        discardWorking()
        startWorking(
            url: url,
            duration: duration,
            // Not our stored format, so saving always encodes it to one.
            isOwnFormat: false,
            originalFileName: nil,
            selection: 0...min(duration, AudioClipLimits.maxDuration),
            isGenerated: true
        )
    }

    private func startWorking(
        url: URL,
        duration: TimeInterval,
        isOwnFormat: Bool,
        originalFileName: String?,
        selection: ClosedRange<TimeInterval>,
        isNewRecording: Bool = false,
        isGenerated: Bool = false
    ) {
        workingIsGenerated = isGenerated
        workingIsNewRecording = isNewRecording
        workingURL = url
        workingDuration = duration
        workingIsOwnFormat = isOwnFormat
        workingOriginalFileName = originalFileName
        self.selection = selection
        waveformBins = []
        stage = .trimming
    }

    func loadWaveform() async {
        guard stage == .trimming, let url = workingURL else { return }

        // Always take the duration from the file itself. A recording's
        // stopwatch time (or an older import's stored value) can differ from
        // the real length by a fraction of a second, and the handles,
        // playhead and waveform all map position to time through this number.
        if let duration = try? await AudioClipProcessor.probeDuration(of: url), duration > 0,
           abs(duration - workingDuration) > 0.005 {
            guard workingURL == url else { return }
            let wasFullSelection = selection.lowerBound <= 0 && selection.upperBound >= workingDuration - 0.005
            workingDuration = duration
            selection = wasFullSelection
                ? 0...duration
                : min(selection.lowerBound, duration)...min(selection.upperBound, duration)
        }
        let bins = (try? await WaveformAnalyzer.amplitudes(ofAudioAt: url, binCount: 240)) ?? []
        guard workingURL == url else { return }
        waveformBins = bins
    }

    func togglePreview() {
        if playback.isPlaying {
            playback.stop()
            return
        }
        guard let url = workingURL, let data = try? Data(contentsOf: url) else { return }
        playback.playPreview(data, range: selection.lowerBound...selection.upperBound, id: previewID)
    }

    func saveTrim() {
        guard stage == .trimming, let url = workingURL, canSaveTrim else { return }
        playback.stop()

        let name = workingOriginalFileName
        let isGenerated = workingIsGenerated

        guard !workingIsOwnFormat || canTrim else {
            if workingIsNewRecording {
                let duration = workingDuration
                clearWorking(deleteFile: false)
                commit(.replaced(StagedAudioClip(fileURL: url, duration: duration, originalFileName: name)))
            } else {
                // Nothing actually changed — leave the card's clip alone.
                discardWorking()
            }
            return
        }

        isProcessing = true
        let range = selection

        Task {
            defer { isProcessing = false }
            do {
                let result = try await AudioClipProcessor.trim(sourceURL: url, range: range, isGenerated: isGenerated)
                try? FileManager.default.removeItem(at: url)
                clearWorking(deleteFile: false)
                commit(.replaced(StagedAudioClip(
                    fileURL: result.url,
                    duration: result.duration,
                    originalFileName: name,
                    isGenerated: isGenerated
                )))
            } catch {
                alert = .processingFailed
            }
        }
    }

    func cancelTrim() {
        playback.stop()
        discardWorking()
    }

    // MARK: - Removing / tearing down

    func removeClip() {
        playback.stop()
        commit(.removed)
    }

    /// Stops everything and drops any unsaved work — the form is going away
    /// or reverting.
    func tearDown() {
        playback.stop()
        if recorder.isRecording {
            recorder.onFinish = nil
            recorder.stop()
            if let url = recorder.currentFileURL {
                try? FileManager.default.removeItem(at: url)
            }
        }
        discardWorking()
        stage = .idle
    }

    private func discardWorking() {
        clearWorking(deleteFile: true)
    }

    private func clearWorking(deleteFile: Bool) {
        if deleteFile, let url = workingURL {
            try? FileManager.default.removeItem(at: url)
        }
        workingURL = nil
        workingDuration = 0
        workingIsGenerated = false
        waveformBins = []
        selection = 0...0
        if stage == .trimming { stage = .idle }
    }
}
