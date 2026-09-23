//
//  AudioRecorderService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import AVFoundation
import Observation

/// Records a card's voice clip to a temp `.m4a` file, with live metering for
/// `VoiceEditorSheet`'s waveform. One recorder per sheet — create a fresh
/// instance each time the sheet appears.
@MainActor
@Observable
final class AudioRecorderService: NSObject {
    enum Failure: Error {
        /// The user declined the system microphone prompt, or had already
        /// denied it. Check `AudioSessionCoordinator.recordPermission`
        /// beforehand to show a friendlier "open Settings" message instead
        /// of letting `start()` throw this.
        case permissionDenied
    }

    private(set) var isRecording = false
    private(set) var elapsed: TimeInterval = 0
    /// Levels sampled roughly 30 times a second while recording, 0...1.
    /// `VoiceEditorSheet`'s live waveform grows by reading this.
    private(set) var levels: [Float] = []
    /// The file the current (or most recent) recording was written to —
    /// the same URL `start()` returned.
    private(set) var currentFileURL: URL?

    /// Called once whenever a recording ends — the user tapping Stop, the
    /// 30s auto-stop, or an interruption — so an owner can react to either
    /// path without having to observe `isRecording` from a view.
    @ObservationIgnored var onFinish: (() -> Void)?

    private var recorder: AVAudioRecorder?
    private var meteringTask: Task<Void, Never>?
    private var startedAt: Date?

    /// Where recordings and imports are staged before they're either
    /// cropped-and-saved or discarded. Wiped at launch by
    /// `AppBootstrapService` — nothing here needs to survive a relaunch.
    /// `nonisolated` so `AudioClipProcessor`'s `@concurrent` functions can
    /// read it without hopping back to the main actor.
    nonisolated static let stagingDirectory: URL = {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("StagedAudio", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    /// Starts recording to a fresh temp file, auto-stopping at
    /// `AudioClipLimits.maxDuration`.
    @discardableResult
    func start() async throws -> URL {
        guard await AudioSessionCoordinator.requestRecordPermission() else {
            throw Failure.permissionDenied
        }

        try AudioSessionCoordinator.activateForRecording()

        let url = Self.stagingDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
            AVEncoderBitRateKey: 64_000
        ]

        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.delegate = self
        recorder.isMeteringEnabled = true
        recorder.record(forDuration: AudioClipLimits.maxDuration)

        self.recorder = recorder
        currentFileURL = url
        startedAt = Date()
        elapsed = 0
        levels = []
        isRecording = true
        startMetering()

        return url
    }

    /// Stops early, before the max-duration auto-stop. Whatever was
    /// recorded up to this point is kept on disk at the URL `start()`
    /// returned.
    func stop() {
        recorder?.stop()
        finish()
    }

    private func finish() {
        let wasRecording = isRecording
        meteringTask?.cancel()
        meteringTask = nil
        isRecording = false
        AudioSessionCoordinator.deactivate()
        if wasRecording { onFinish?() }
    }

    private func startMetering() {
        meteringTask = Task { [weak self] in
            while let self, self.isRecording, !Task.isCancelled {
                self.updateMeter()
                try? await Task.sleep(for: .seconds(1.0 / 30.0))
            }
        }
    }

    private func updateMeter() {
        guard let recorder, let startedAt else { return }
        recorder.updateMeters()
        elapsed = Date().timeIntervalSince(startedAt)
        levels.append(normalizedLevel(fromDecibels: recorder.averagePower(forChannel: 0)))
    }

    /// Maps `AVAudioRecorder`'s roughly -160...0 dB scale to a friendlier
    /// 0...1 range for drawing, treating anything quieter than -50dB as
    /// silence (below that is mostly just noise-floor hiss, not signal).
    private func normalizedLevel(fromDecibels decibels: Float) -> Float {
        let minDecibels: Float = -50
        guard decibels.isFinite, decibels > minDecibels else { return 0 }
        return min(1, max(0, (decibels - minDecibels) / -minDecibels))
    }
}

extension AudioRecorderService: AVAudioRecorderDelegate {
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.finish()
        }
    }
}
