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
    /// trimmed-and-saved or discarded. Wiped at launch by `clearStagedAudio` —
    /// nothing here needs to survive a relaunch.
    /// `nonisolated` so `AudioClipProcessor`'s `@concurrent` functions can
    /// read it without hopping back to the main actor.
    nonisolated static let stagingDirectory: URL = {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("StagedAudio", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    /// Staged recordings and imports never need to survive a relaunch — the
    /// Add Card and Edit Card flows commit them to a `CardAsset` (or clean
    /// up after themselves) well before the app could be backgrounded and
    /// killed mid-edit. This sweep only exists to catch that edge case.
    static func clearStagedAudio() {
        let contents = try? FileManager.default.contentsOfDirectory(at: stagingDirectory, includingPropertiesForKeys: nil)
        for url in contents ?? [] {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Starts recording to a fresh temp file, auto-stopping at
    /// `AudioClipLimits.maxDuration`.
    @discardableResult
    func start() async throws -> URL {
        guard await AudioSessionCoordinator.requestRecordPermission() else {
            throw Failure.permissionDenied
        }

        try await AudioSessionCoordinator.activateForRecording()

        let url = Self.stagingDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        let recorder = try await Self.startRecorder(url: url, maxDuration: AudioClipLimits.maxDuration, delegate: self)

        self.recorder = recorder
        currentFileURL = url
        startedAt = Date()
        elapsed = 0
        levels = []
        isRecording = true
        startMetering()

        return url
    }

    /// Creates the recorder and starts it. Starting makes AVFoundation activate the audio session
    /// synchronously, which blocked the main thread for about 0.17 s (measured in the simulator),
    /// so it runs off the main thread. The recorder is handed back and only used on the main
    /// actor from then on, so it is never touched from two threads at once.
    @concurrent
    private static func startRecorder(url: URL, maxDuration: TimeInterval, delegate: AudioRecorderService) async throws -> sending AVAudioRecorder {
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
            AVEncoderBitRateKey: 64_000
        ]
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.delegate = delegate
        recorder.isMeteringEnabled = true
        recorder.record(forDuration: maxDuration)
        return recorder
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
        levels.append(WaveformAnalyzer.normalizedLevel(fromDecibels: recorder.averagePower(forChannel: 0)))
    }
}

extension AudioRecorderService: AVAudioRecorderDelegate {
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.finish()
        }
    }
}
