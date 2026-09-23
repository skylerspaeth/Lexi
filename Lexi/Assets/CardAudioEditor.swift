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
/// (a modal launched from inside the Add Word / Edit Card modal, which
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
    var alert: Alert?
    private(set) var isProcessing = false

    // Trimming: always a disposable temp copy, never the draft's own file.
    private(set) var workingURL: URL?
    private(set) var workingDuration: TimeInterval = 0
    private(set) var waveformBins: [Float] = []
    var selection: ClosedRange<TimeInterval> = 0...0
    private var workingIsOwnFormat = false
    private var workingIsModified = false
    private var workingOriginalFileName: String?

    /// Applies a change to the card's staged audio. Set by
    /// `cardAudioEditor(_:draft:)`.
    @ObservationIgnored var commit: (CardAudioDraft) -> Void = { _ in }

    private let clipID = UUID()
    private let previewID = UUID()

    var canCrop: Bool {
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
        guard recorder.elapsed > 0.1 else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        // Metering can overshoot the auto-stop by a frame or two.
        let duration = min(recorder.elapsed, AudioClipLimits.maxDuration)
        commit(.replaced(StagedAudioClip(fileURL: url, duration: duration, originalFileName: nil)))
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
                    let normalized = try await AudioClipProcessor.crop(sourceURL: imported.url, range: 0...imported.duration)
                    try? FileManager.default.removeItem(at: imported.url)
                    discardWorking()
                    commit(.replaced(StagedAudioClip(
                        fileURL: normalized.url,
                        duration: normalized.duration,
                        originalFileName: pickedName
                    )))
                } else {
                    // Too long to keep: has to be cropped down first.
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
    func beginTrimming(data: Data, duration: TimeInterval?, originalFileName: String?) {
        guard stage == .idle else { return }
        dismissKeyboard()
        playback.stop()

        let url = AudioRecorderService.stagingDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        guard (try? data.write(to: url)) != nil else { return }

        let length = duration ?? 0
        startWorking(url: url, duration: length, isOwnFormat: true, originalFileName: originalFileName, selection: 0...length)
    }

    private func startWorking(
        url: URL,
        duration: TimeInterval,
        isOwnFormat: Bool,
        originalFileName: String?,
        selection: ClosedRange<TimeInterval>
    ) {
        workingURL = url
        workingDuration = duration
        workingIsOwnFormat = isOwnFormat
        workingIsModified = false
        workingOriginalFileName = originalFileName
        self.selection = selection
        waveformBins = []
        stage = .trimming
    }

    func loadWaveform() async {
        guard stage == .trimming, let url = workingURL else { return }

        // An existing clip's duration can be unknown (older imports) —
        // re-derive it from the file rather than trusting a missing value.
        if workingDuration <= 0, let duration = try? await AudioClipProcessor.probeDuration(of: url), duration > 0 {
            workingDuration = duration
            selection = 0...duration
        }
        let bins = (try? await WaveformAnalyzer.amplitudes(ofAudioAt: url, binCount: 120)) ?? []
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

    /// Applies the current selection in place — repeatable, so a long import
    /// can be cropped coarsely and then refined.
    func crop() {
        guard stage == .trimming, let url = workingURL, canCrop else { return }
        playback.stop()
        isProcessing = true
        let range = selection

        Task {
            defer { isProcessing = false }
            do {
                let result = try await AudioClipProcessor.crop(sourceURL: url, range: range)
                try? FileManager.default.removeItem(at: url)
                workingURL = result.url
                workingDuration = result.duration
                workingIsOwnFormat = true
                workingIsModified = true
                selection = 0...result.duration
                waveformBins = []
            } catch {
                alert = .processingFailed
            }
        }
    }

    func saveTrim() {
        guard stage == .trimming, let url = workingURL, canSaveTrim else { return }
        playback.stop()

        let skipEncoding = workingIsOwnFormat && !canCrop
        guard workingIsModified || !skipEncoding else {
            // Nothing actually changed — leave the card's clip alone.
            discardWorking()
            return
        }

        isProcessing = true
        let range = selection
        let duration = workingDuration
        let name = workingOriginalFileName

        Task {
            defer { isProcessing = false }
            do {
                let finalURL: URL
                let finalDuration: TimeInterval
                if skipEncoding {
                    finalURL = url
                    finalDuration = duration
                } else {
                    let result = try await AudioClipProcessor.crop(sourceURL: url, range: range)
                    try? FileManager.default.removeItem(at: url)
                    finalURL = result.url
                    finalDuration = result.duration
                }
                clearWorking(deleteFile: false)
                commit(.replaced(StagedAudioClip(fileURL: finalURL, duration: finalDuration, originalFileName: name)))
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
        waveformBins = []
        selection = 0...0
        if stage == .trimming { stage = .idle }
    }
}
