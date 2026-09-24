//
//  TimeFormatting.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import Foundation

/// Shared mm:ss formatting for audio clip UI (durations, trim handles). Only
/// ever shows clips up to `AudioClipLimits.maxDuration`, so a plain
/// minutes:seconds format is all this needs — no hours, no localized units.
nonisolated enum TimeFormatting {
    /// A live counter (`isLive`) counts whole elapsed seconds — it truncates,
    /// so it never runs ahead of the clock, and shows no tenths, which would
    /// just flicker. A stored duration is rounded, and shows tenths under one
    /// second since those clips would otherwise all read "0:00" or "0:01".
    static func clock(_ seconds: TimeInterval, isLive: Bool = false) -> String {
        if isLive {
            let totalSeconds = Int(max(0, seconds).rounded(.down))
            return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
        }
        if seconds < 1 {
            let tenths = Int((max(0, seconds) * 10).rounded(.down))
            return String(format: "0:00.%d", tenths)
        }
        let totalSeconds = Int(seconds.rounded())
        return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
    }
}
