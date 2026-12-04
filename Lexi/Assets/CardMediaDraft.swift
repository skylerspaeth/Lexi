//
//  CardMediaDraft.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import Foundation

/// A staged, not-yet-saved change to a card's media, used by both the Add
/// Word and Edit Card flows so the same "stage now, commit on Save" flow
/// works even before the `Card` exists yet. `photo` will join `audio` here
/// once image attachments are implemented (CLAUDE.md §13) — callers already
/// pass this whole struct through, so that won't touch their signatures.
struct CardMediaDraft {
    var audio: CardAudioDraft = .unchanged
}

enum CardAudioDraft {
    case unchanged
    case replaced(StagedAudioClip)
    case removed
}

/// A recorded-or-picked clip that hasn't been saved to a card yet. `fileURL`
/// points at a temp `.m4a` file. If the draft is abandoned (cancel, dismiss),
/// the caller should remove it; any left behind are swept at next launch by
/// `AudioRecorderService.clearStagedAudio`.
struct StagedAudioClip {
    nonisolated static let mimeType = "audio/mp4"

    let fileURL: URL
    let duration: TimeInterval
    let originalFileName: String?
    /// Whether the clip was synthesized by the app rather than recorded or
    /// picked by the user.
    var isGenerated = false
}
