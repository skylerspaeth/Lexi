//
//  AudioPlaybackService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import AVFoundation
import Observation

/// Plays a card's voice clip, or previews a selection while trimming.
/// Starting a new clip always stops whatever this instance was already
/// playing, which is what gives the Practice speaker button its
/// tap-to-restart behavior for free.
@MainActor
@Observable
final class AudioPlaybackService: NSObject {
    private(set) var isPlaying = false
    /// Identifies the clip currently loaded (a `CardAsset.id` in Practice, or
    /// any stand-in id the trim sheet chooses), so a caller with several
    /// possible clips can tell whether `isPlaying` refers to the one it
    /// cares about.
    private(set) var playingID: UUID?

    private var player: AVAudioPlayer?
    /// The live playhead, in seconds into the clip. Not observable — views
    /// that draw it poll it from a `TimelineView` while `isPlaying`.
    var currentTime: TimeInterval { player?.currentTime ?? 0 }
    private var previewStopTask: Task<Void, Never>?
    private var startTask: Task<Void, Never>?

    /// Plays `data` in full.
    func play(_ data: Data, id: UUID) {
        start(data, id: id, range: nil)
    }

    /// Plays only `range` of `data`, then stops — used by the trim sheet to
    /// preview the current selection. `range` is clamped to the clip's
    /// actual duration.
    func playPreview(_ data: Data, range: ClosedRange<TimeInterval>, id: UUID) {
        start(data, id: id, range: range)
    }

    /// Activating the audio session can take a while (iOS pauses other
    /// audio and waits for the headphones), so it is awaited asynchronously
    /// and the UI shows the clip as playing meanwhile. A `stop()` or a newer
    /// clip during the wait cancels this one.
    private func start(_ data: Data, id: UUID, range: ClosedRange<TimeInterval>?) {
        stop()
        playingID = id
        isPlaying = true
        startTask = Task { [weak self] in
            do {
                try await AudioSessionCoordinator.activateForPlayback()
                guard let self else { return }
                guard !Task.isCancelled else {
                    // The activation outlived its clip: undo it, unless a newer clip is starting.
                    if startTask == nil { AudioSessionCoordinator.deactivate() }
                    return
                }
                let player = try await Self.preparedPlayer(for: data, delegate: self)
                guard !Task.isCancelled else {
                    if startTask == nil { AudioSessionCoordinator.deactivate() }
                    return
                }
                var previewDuration: TimeInterval?
                if let range {
                    let start = min(max(0, range.lowerBound), player.duration)
                    player.currentTime = start
                    previewDuration = min(range.upperBound, player.duration) - start
                }
                player.play()
                self.player = player
                startTask = nil
                if let previewDuration { schedulePreviewStop(after: previewDuration) }
            } catch {
                if !Task.isCancelled { self?.stop() }
            }
        }
    }

    /// Creates the player and prepares it. Preparing makes AVFoundation activate the audio session
    /// synchronously on the calling thread (about 0.02-0.03 s, measured in the simulator), so it
    /// runs off the main thread. The player is handed back and only used on the main actor after.
    @concurrent
    private static func preparedPlayer(for data: Data, delegate: AudioPlaybackService) async throws -> sending AVAudioPlayer {
        let player = try AVAudioPlayer(data: data)
        player.delegate = delegate
        player.prepareToPlay()
        return player
    }

    func stop() {
        startTask?.cancel()
        startTask = nil
        previewStopTask?.cancel()
        previewStopTask = nil
        player?.stop()
        player = nil
        isPlaying = false
        playingID = nil
        AudioSessionCoordinator.deactivate()
    }

    private func schedulePreviewStop(after duration: TimeInterval) {
        guard duration > 0 else {
            stop()
            return
        }
        previewStopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }
}

extension AudioPlaybackService: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.stop()
        }
    }
}
