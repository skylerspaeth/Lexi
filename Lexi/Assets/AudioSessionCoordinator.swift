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
    /// Configures the session for playing a card's clip. Uses the
    /// `.playback` category so it plays with the ring/silent switch off —
    /// the way system-standard media playback (video, music, podcasts)
    /// does — with the `.voicePrompt` mode and duck/interrupt options Apple
    /// documents for short spoken prompts (its own example is a turn-by-turn
    /// app's driving directions): other music briefly ducks, other spoken
    /// audio pauses, and both resume once `deactivate()` is called.
    static func activateForPlayback() throws {
        let session = AVAudioSession.sharedInstance()
        let options: AVAudioSession.CategoryOptions = [.duckOthers, .interruptSpokenAudioAndMixWithOthers]
        do {
            try session.setCategory(.playback, mode: .voicePrompt, options: options)
        } catch {
            // Some device/route combinations reject `.voicePrompt` — fall
            // back to the default mode rather than failing playback outright.
            try session.setCategory(.playback, options: options)
        }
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
