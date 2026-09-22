//
//  AudioClipLimits.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import Foundation

/// Limits shared by the recorder, the trim UI and the file-import validator,
/// so all three agree on what a "valid" clip is.
enum AudioClipLimits {
    /// The longest a saved clip may be. The recorder stops itself at this
    /// point; a longer imported file must be cropped to fit before Done.
    static let maxDuration: TimeInterval = 30

    /// The shortest a trimmed selection may be — small enough for a single
    /// syllable, large enough that an imprecise drag can't produce a
    /// near-silent sliver of a clip.
    static let minSelectionDuration: TimeInterval = 0.3
}
