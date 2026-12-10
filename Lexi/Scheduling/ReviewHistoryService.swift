//
//  ReviewHistoryService.swift
//  Lexi
//

import Foundation

/// One past review of a card, with what the four rating buttons offered then.
nonisolated struct ReviewHistoryRow: Identifiable, Equatable, Sendable {
    var id: UUID
    var reviewedAt: Date
    var chosen: ReviewRating
    /// The button labels ("10m", "4d") as they read at `reviewedAt`.
    var intervals: [ReviewRating: String]
    /// Seconds the card was on screen before it was rated; 0 when unknown.
    var durationSeconds: Double
    /// The time since the card's review before this one, as a button label; nil for the first.
    var sinceLastReview: String?
    /// 1 for the card's first review.
    var number: Int
    var nextDueAt: Date?
}

/// Rebuilds, from `ReviewEvent`s, what the rating buttons showed at each review.
/// Nothing is stored: an event's `previousState` and `reviewedAt` are exactly the
/// input the buttons were computed from.
nonisolated enum ReviewHistoryService {
    /// The label for each rating's next due date, as on the practice buttons.
    static func intervals(
        deckID: UUID,
        cardID: UUID,
        state: ReviewStateSnapshot?,
        at reviewedAt: Date,
        using scheduler: some SpacedRepetitionScheduler
    ) -> [ReviewRating: String] {
        let input = ReviewSchedulingInput(deckID: deckID, cardID: cardID, currentState: state, reviewedAt: reviewedAt)
        return ReviewRating.allCases.reduce(into: [:]) { intervals, rating in
            guard let dueAt = try? scheduler.previewDueDate(input: input, rating: rating),
                  let interval = ReviewIntervalFormatter.string(from: reviewedAt, to: dueAt) else { return }
            intervals[rating] = interval
        }
    }

    /// The card's reviews, newest first.
    static func rows(
        for events: [ReviewEvent],
        using scheduler: some SpacedRepetitionScheduler
    ) -> [ReviewHistoryRow] {
        events
            .sorted { ReviewReplayService.isReplayedBefore($1, $0) }
            .enumerated()
            .map { index, event in
                ReviewHistoryRow(
                    id: event.id,
                    reviewedAt: event.reviewedAt,
                    chosen: event.rating,
                    // A first review has no previous state: a new card, as replay treats it.
                    intervals: intervals(
                        deckID: event.deckID,
                        cardID: event.cardID,
                        state: event.previousState ?? ReviewStateSnapshot(),
                        at: event.reviewedAt,
                        using: scheduler
                    ),
                    durationSeconds: event.durationSeconds,
                    sinceLastReview: event.previousState?.lastReviewedAt.flatMap {
                        ReviewIntervalFormatter.string(from: $0, to: event.reviewedAt)
                    },
                    number: events.count - index,
                    nextDueAt: event.resultingState?.dueAt
                )
            }
    }
}
