//
//  AudioSessionCoordinator.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import AVFoundation

/// Single owner of the process-wide `AVAudioSession` configuration for
/// card-clip recording and playback. Nothing else in the app should touch
/// `AVAudioSession.sharedInstance()` directly, or the two configurations
/// below would fight over one app-wide category.
@MainActor
enum AudioSessionCoordinator {
    /// Configures the session for playing a card's clip. `.playback` with
    /// the plain default mode is exactly what standard media apps (video,
    /// music, podcasts) use: it plays with the ring/silent switch off, and
    /// — importantly — its level is controlled solely by the volume
    /// buttons/slider, never the ringer volume. The `.voicePrompt` mode
    /// (meant for turn-by-turn-style spoken prompts, with CarPlay-specific
    /// routing behavior) looked like a closer match on paper, but in
    /// practice tied playback to the ringer/mute switch instead of the
    /// volume control — exactly the wrong result — so plain `.default` mode
    /// is what's used here.
    ///
    /// No ducking or mixing options, on purpose: like a music app, the session
    /// is a primary one that pauses other audio. With `.duckOthers` /
    /// `.interruptSpokenAudioAndMixWithOthers`, AirPods that were playing from
    /// another device (a Mac) were never handed over, and the clip came out of
    /// the phone's speaker instead. Other audio resumes on `deactivate()`.
    static func activateForPlayback() async throws {
        await pendingDeactivation?.value
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [])
        try await activate()
    }

    /// Configures the session for recording a new clip. `.bluetoothHighQualityRecording` records
    /// from AirPods at full bandwidth, as Voice Memos does; with only `.allowBluetoothHFP` the
    /// first second was muffled while the headset switched to its call-quality profile. HFP stays
    /// as the fallback for headsets that don't support the high-quality mode.
    static func activateForRecording() async throws {
        await pendingDeactivation?.value
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .default,
            options: [.defaultToSpeaker, .allowBluetoothHFP, .bluetoothHighQualityRecording]
        )
        try await activate()
    }

    /// Activating and deactivating can block while iOS pauses other audio and waits for the
    /// headphones, so neither may run on the main thread. iOS 27 has asynchronous calls for
    /// this; iOS 26 only has the blocking `setActive`, which is therefore run off the main thread.
    private static func activate() async throws {
        if #available(iOS 27, *) {
            _ = try await AVAudioSession.sharedInstance().activate(options: [])
        } else {
            try await setActive(true)
        }
    }

    @concurrent
    private nonisolated static func setActive(
        _ isActive: Bool,
        options: AVAudioSession.SetActiveOptions = []
    ) async throws {
        try AVAudioSession.sharedInstance().setActive(isActive, options: options)
    }

    /// The deactivation still in flight, if any. The system performs it on a concurrent queue, so
    /// nothing orders it before a later activation by itself: activation waits for it here instead,
    /// or a stop followed straight away by a new clip could deactivate the session the new clip
    /// just activated.
    private static var pendingDeactivation: Task<Void, Never>?

    /// Releases the session so other apps' audio (paused or ducked while
    /// ours was active) can resume at full volume. Safe to call even if the
    /// session was never activated. Returns immediately; the deactivation runs in the background.
    static func deactivate() {
        let previous = pendingDeactivation
        pendingDeactivation = Task {
            await previous?.value
            if #available(iOS 27, *) {
                _ = try? await AVAudioSession.sharedInstance().deactivate(options: .notifyOthersOnDeactivation)
            } else {
                try? await setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }

    static var recordPermission: AVAudioApplication.recordPermission {
        AVAudioApplication.shared.recordPermission
    }

    /// Resolves once the user has answered the system prompt (or
    /// immediately, if they already have). `AVAudioApplication` has no
    /// built-in `async` form of this, so this just wraps its
    /// completion-handler API.
    static func requestRecordPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }
}
