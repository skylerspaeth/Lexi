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

    /// The default hour a new day starts at when counting the days between
    /// reviews, like Anki's "next day starts at" (its default is also 4am), so
    /// a late evening session never straddles the day change. User-adjustable.
    static let defaultDayStartHour = 4

    private let engine: FSRS
    private let timeZone: TimeZone
    private let dayStartHour: Int

    init(
        parameters: FSRSParameters = FSRSParameters(w: FSRSDefaults.defaultWv6),
        timeZone: TimeZone = .current,
        dayStartHour: Int = defaultDayStartHour
    ) {
        self.engine = FSRS(parameters: parameters)
        self.timeZone = timeZone
        self.dayStartHour = min(max(dayStartHour, 0), 23)
    }

    /// swift-fsrs counts the days between two reviews as UTC calendar days,
    /// which splits a session in two whenever it crosses UTC midnight (4pm
    /// Pacific, 7pm Eastern) and turns the same-day short-term update into a
    /// next-day one, e.g. a 7 day first interval instead of 2. The engine is
    /// therefore given dates shifted so that its UTC day is the user's local
    /// day (rolling over at `dayStartHour`), and the shift is undone on the
    /// way out. Each date is shifted by its own offset, so DST is handled.
    private func dayShift(at date: Date) -> TimeInterval {
        TimeInterval(timeZone.secondsFromGMT(for: date) - dayStartHour * 3_600)
    }

    func scheduleReview(
        input: ReviewSchedulingInput,
        rating: ReviewRating
    ) throws -> ReviewSchedulingResult {
        let currentState = input.currentState ?? ReviewStateSnapshot(
            phase: .new,
            dueAt: input.reviewedAt
        )
        let shift = dayShift(at: input.reviewedAt)
        let shiftedNow = input.reviewedAt.addingTimeInterval(shift)
        let schedule = { (grade: Rating) throws in try engine.next(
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
                // Never later than now: a clock set back, or a move west within
                // the same day, would otherwise make the gap negative, which the
                // engine rejects, leaving the card impossible to rate.
                lastReview: currentState.lastReviewedAt.map {
                    min($0.addingTimeInterval(dayShift(at: $0)), shiftedNow)
                }
            ),
            now: shiftedNow,
            grade: grade
        ) }
        let item = try schedule(Self.fsrsRating(from: rating))
        var nextCard = item.card
        // Like Anki, never offer the same interval on Good and Easy. When a card graduates
        // out of (re)learning, the engine only enforces that spacing for cards already in
        // review, so both can land on "1d".
        if rating == .easy, currentState.phase != .review, nextCard.state == .review {
            let good = try schedule(.good).card
            if good.state == .review, nextCard.scheduledDays <= good.scheduledDays {
                nextCard.scheduledDays = good.scheduledDays + 1
                nextCard.due = good.due.addingTimeInterval(86_400)
            }
        }
        let nextState = ReviewStateSnapshot(
            phase: Self.reviewPhase(from: nextCard.state),
            // The engine adds the interval to the shifted review time. Intervals
            // are whole minutes or days, so round off the shifting's float noise.
            dueAt: input.reviewedAt.addingTimeInterval(
                nextCard.due.timeIntervalSince(input.reviewedAt.addingTimeInterval(shift)).rounded()
            ),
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
            lastReviewedAt: input.reviewedAt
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
