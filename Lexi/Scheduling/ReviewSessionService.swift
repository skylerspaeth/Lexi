//
//  ReviewSessionService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 6/7/26.
//

import Foundation
import SwiftData

enum ReviewSessionService {
    @MainActor
    @discardableResult
    static func recordReview(
        card: Card,
        reviewState: ReviewState?,
        rating: ReviewRating,
        reviewedAt: Date = Date(),
        duration: TimeInterval = 0,
        scheduler: SpacedRepetitionScheduler? = nil,
        in context: ModelContext
    ) throws -> ReviewEvent {
        let state = try reviewState ?? existingReviewState(
            deckID: card.deckID,
            cardID: card.id,
            in: context
        ) ?? createInitialReviewState(for: card, in: context)

        let input = ReviewSchedulingInput(
            deckID: card.deckID,
            cardID: card.id,
            currentState: state.snapshot,
            reviewedAt: reviewedAt
        )
        let scheduler = try scheduler ?? FSRSSchedulerService(
            dayStartHour: LexiDataService.settings(in: context).dayStartHour
        )
        let result = try scheduler.scheduleReview(input: input, rating: rating)
        let event = ReviewEvent(draft: result.eventDraft)
        event.durationSeconds = max(0, duration)

        context.insert(event)
        state.apply(result.nextState, updatedAt: reviewedAt)
        state.deckID = card.deckID
        state.cardID = card.id

        try context.save()
        return event
    }

    @MainActor
    private static func existingReviewState(
        deckID: UUID,
        cardID: UUID,
        in context: ModelContext
    ) throws -> ReviewState? {
        let states = try context.fetch(FetchDescriptor<ReviewState>())
        return states
            .filter { $0.deckID == deckID && $0.cardID == cardID && $0.deletedAt == nil }
            .sorted { $0.updatedAt > $1.updatedAt }
            .first
    }

    @MainActor
    private static func createInitialReviewState(
        for card: Card,
        in context: ModelContext
    ) -> ReviewState {
        let state = ReviewState(deckID: card.deckID, cardID: card.id, phase: .new)
        context.insert(state)
        return state
    }
}

