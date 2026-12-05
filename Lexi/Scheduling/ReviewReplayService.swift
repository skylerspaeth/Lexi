//
//  ReviewReplayService.swift
//  Lexi
//
//  Rebuilds a card's scheduling state from its review history (CLAUDE.md §20,
//  §21). The history is the source of truth; a `ReviewState` is only its
//  cached projection.
//

import Foundation

nonisolated enum ReviewReplayService {
    /// The order events replay in. It is total, so every device that holds the
    /// same events agrees on it, whichever order they arrived or were fetched in.
    static func isReplayedBefore(_ lhs: ReviewEvent, _ rhs: ReviewEvent) -> Bool {
        if lhs.reviewedAt != rhs.reviewedAt { return lhs.reviewedAt < rhs.reviewedAt }
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    /// The state a card ends in after its `events` (all of one card, in any
    /// order) are rated one after another from a new card. Nil without events.
    static func projection(
        of events: [ReviewEvent],
        deckID: UUID,
        cardID: UUID,
        using scheduler: SpacedRepetitionScheduler
    ) throws -> ReviewStateSnapshot? {
        var state: ReviewStateSnapshot?
        for event in events.sorted(by: { isReplayedBefore($0, $1) }) {
            state = try scheduler.scheduleReview(
                input: ReviewSchedulingInput(
                    deckID: deckID,
                    cardID: cardID,
                    currentState: state ?? ReviewStateSnapshot(),
                    reviewedAt: event.reviewedAt
                ),
                rating: event.rating
            ).nextState
        }
        return state
    }
}
