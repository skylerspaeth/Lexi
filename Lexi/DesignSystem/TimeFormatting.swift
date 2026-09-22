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
    static func clock(_ seconds: TimeInterval) -> String {
        let totalSeconds = Int(seconds.rounded())
        return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
    }
}
