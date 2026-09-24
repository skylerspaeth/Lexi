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
    /// point; a longer imported file must be trimmed to fit before Done.
    static let maxDuration: TimeInterval = 30

    /// The shortest a trimmed selection may be.
    static let minSelectionDuration: TimeInterval = 0.1
}
