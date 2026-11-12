//
//  VoiceSamplePlayer.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/22/26.
//

import Foundation
import Observation

/// Plays the sample clip bundled with each voice, so voices can be compared
/// by ear without downloading any of them.
@MainActor
@Observable
final class VoiceSamplePlayer {
    enum Status: Equatable {
        case idle
        case playing
    }

    private let playback = AudioPlaybackService()
    private let playbackID = UUID()
    private var activeID: String?

    func status(of pack: VoicePack) -> Status {
        activeID == pack.id && playback.isPlaying ? .playing : .idle
    }

    /// Plays the sample, or stops it if it is already going.
    func toggle(_ pack: VoicePack) {
        let wasPlaying = status(of: pack) == .playing
        stop()
        guard !wasPlaying, let url = pack.sampleURL, let data = try? Data(contentsOf: url) else { return }

        activeID = pack.id
        playback.play(data, id: playbackID)
    }

    func stop() {
        playback.stop()
        activeID = nil
    }

    /// For when the form showing the voices goes away: stops the sample and
    /// lets go of the voice that was held for download while it was chosen.
    func finish() {
        stop()
        VoicePackStore.shared.releaseHold()
    }
}
