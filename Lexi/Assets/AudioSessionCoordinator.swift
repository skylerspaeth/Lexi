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
    /// `nonisolated`: activating can block while iOS pauses other audio and waits
    /// for the headphones, so callers run it off the main thread.
    nonisolated static func activateForPlayback() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [])
        try session.setActive(true)
    }

    /// Configures the session for recording a new clip.
    static func activateForRecording() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .default,
            options: [.defaultToSpeaker, .allowBluetoothHFP]
        )
        try session.setActive(true)
    }

    /// Releases the session so other apps' audio (paused or ducked while
    /// ours was active) can resume at full volume. Safe to call even if the
    /// session was never activated.
    static func deactivate() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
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
