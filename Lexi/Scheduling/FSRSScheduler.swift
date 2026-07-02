//
//  FSRSScheduler.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation
import class FSRS.FSRS
import class FSRS.FSRSDefaults
import enum FSRS.CardState
import enum FSRS.Rating
import struct FSRS.FSRSParameters

nonisolated enum SchedulingError: Error, Equatable {
    case invalidReviewPhase
}

nonisolated struct FSRSSchedulerService: SpacedRepetitionScheduler {
    static let schedulerVersion = "swift-fsrs main FSRS-6"

    private let engine: FSRS

    init(parameters: FSRSParameters = FSRSParameters(w: FSRSDefaults.defaultWv6)) {
        self.engine = FSRS(parameters: parameters)
    }

    func scheduleReview(
        input: ReviewSchedulingInput,
        rating: ReviewRating
    ) throws -> ReviewSchedulingResult {
        let currentState = input.currentState ?? ReviewStateSnapshot(
            phase: .new,
            dueAt: input.reviewedAt
        )
        let item = try engine.next(
            card: .init(
                due: currentState.dueAt ?? input.reviewedAt,
                stability: currentState.stability ?? 0,
                difficulty: currentState.difficulty ?? 0,
                elapsedDays: Double(currentState.elapsedDays),
                scheduledDays: Double(currentState.scheduledDays),
                learningSteps: currentState.learningStepIndex,
                reps: currentState.reps,
                lapses: currentState.lapses,
                state: try Self.fsrsCardState(from: currentState.phase),
                lastReview: currentState.lastReviewedAt
            ),
            now: input.reviewedAt,
            grade: Self.fsrsRating(from: rating)
        )
        let nextCard = item.card
        let nextState = ReviewStateSnapshot(
            phase: Self.reviewPhase(from: nextCard.state),
            dueAt: nextCard.due,
            learningStepIndex: nextCard.learningSteps,
            isBuried: false,
            buriedUntil: nil,
            isSuspended: false,
            stability: nextCard.stability,
            difficulty: nextCard.difficulty,
            elapsedDays: Int(nextCard.elapsedDays.rounded()),
            scheduledDays: Int(nextCard.scheduledDays.rounded()),
            reps: nextCard.reps,
            lapses: nextCard.lapses,
            lastReviewedAt: nextCard.lastReview
        )

        let eventDraft = ReviewEventDraft(
            deckID: input.deckID,
            cardID: input.cardID,
            rating: rating,
            schedulerKind: .fsrs,
            schedulerVersion: Self.schedulerVersion,
            reviewedAt: input.reviewedAt,
            elapsedDays: Int(item.log.elapsedDays.rounded()),
            previousState: input.currentState,
            resultingState: nextState
        )

        return ReviewSchedulingResult(nextState: nextState, eventDraft: eventDraft)
    }

    func retrievability(for snapshot: ReviewStateSnapshot, now: Date = Date()) throws -> String {
        try engine.getRetrievability(
            card: .init(
                due: snapshot.dueAt ?? now,
                stability: snapshot.stability ?? 0,
                difficulty: snapshot.difficulty ?? 0,
                elapsedDays: Double(snapshot.elapsedDays),
                scheduledDays: Double(snapshot.scheduledDays),
                learningSteps: snapshot.learningStepIndex,
                reps: snapshot.reps,
                lapses: snapshot.lapses,
                state: try Self.fsrsCardState(from: snapshot.phase),
                lastReview: snapshot.lastReviewedAt
            ),
            now: now
        ).string
    }

    static func fsrsRating(from rating: ReviewRating) -> Rating {
        switch rating {
        case .again:
            .again
        case .hard:
            .hard
        case .good:
            .good
        case .easy:
            .easy
        }
    }

    static func fsrsCardState(from phase: ReviewPhase) throws -> CardState {
        switch phase {
        case .new:
            .new
        case .learning:
            .learning
        case .review:
            .review
        case .relearning:
            .relearning
        }
    }

    static func reviewPhase(from cardState: CardState) -> ReviewPhase {
        switch cardState {
        case .new:
            .new
        case .learning:
            .learning
        case .review:
            .review
        case .relearning:
            .relearning
        }
    }
}

typealias FSRSScheduler = FSRSSchedulerService
