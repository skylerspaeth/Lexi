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

    /// Plays `data` in full.
    func play(_ data: Data, id: UUID) {
        stop()

        do {
            try AudioSessionCoordinator.activateForPlayback()
            let player = try AVAudioPlayer(data: data)
            player.delegate = self
            player.prepareToPlay()
            player.play()
            self.player = player
            playingID = id
            isPlaying = true
        } catch {
            stop()
        }
    }

    /// Plays only `range` of `data`, then stops — used by the trim sheet to
    /// preview the current selection. `range` is clamped to the clip's
    /// actual duration.
    func playPreview(_ data: Data, range: ClosedRange<TimeInterval>, id: UUID) {
        stop()

        do {
            try AudioSessionCoordinator.activateForPlayback()
            let player = try AVAudioPlayer(data: data)
            player.delegate = self
            player.prepareToPlay()
            let start = min(max(0, range.lowerBound), player.duration)
            let end = min(range.upperBound, player.duration)
            player.currentTime = start
            player.play()
            self.player = player
            playingID = id
            isPlaying = true
            schedulePreviewStop(after: end - start)
        } catch {
            stop()
        }
    }

    func stop() {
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
