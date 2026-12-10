//
//  ReviewSummaryService.swift
//  Lexi
//

import Foundation

/// Plain-language reasons for a card's schedule, picked from its latest review.
/// Each line is a whole localized sentence (never joined fragments), so it reads
/// naturally in every language.
nonisolated enum ReviewSummaryService {
    /// Localization keys of the sentences to show, most important first.
    static func lineKeys(for events: [ReviewEvent]) -> [String] {
        guard let latest = events.max(by: ReviewReplayService.isReplayedBefore) else {
            return ["reviewSummary.new"]
        }
        let phase = latest.resultingState?.phase ?? .review

        switch latest.rating {
        case .again:
            return ["reviewSummary.again"]
        case .hard:
            return ["reviewSummary.hard"]
        case .good, .easy:
            if phase == .learning || phase == .relearning { return ["reviewSummary.learning"] }
            // Came back at least twice as late as planned and still remembered it.
            let planned = latest.previousState?.scheduledDays ?? 0
            let isLate = planned >= 1 && latest.elapsedDays >= planned * 2
            return [isLate ? "reviewSummary.late" : "reviewSummary.remembered", "reviewSummary.easyHint"]
        }
    }
}
