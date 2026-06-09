//
//  FSRSScheduler.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation

nonisolated enum SchedulingError: Error, Equatable {
    case invalidReviewPhase
}

// Minimal MVP implementation of a spaced-repetition scheduler that does not
// depend on the external FSRS package. This keeps the public surface intact
// and unblocks compilation. You can swap in a real FSRS engine later.
nonisolated struct FSRSSchedulerService: SpacedRepetitionScheduler {
    private static let schedulerVersion = "mvp-scheduler v0"

    init() {}

    func scheduleReview(
        input: ReviewSchedulingInput,
        rating: ReviewRating
    ) throws -> ReviewSchedulingResult {
        // Derive a baseline current state
        let currentState = input.currentState ?? ReviewStateSnapshot(
            phase: .new,
            dueAt: input.reviewedAt
        )

        // Compute next state using a simple heuristic based on rating
        let next = nextState(from: currentState, rating: rating, reviewedAt: input.reviewedAt)

        // Derive elapsedDays as the integer days between last review (if any) and now
        let elapsedDays: Int = {
            guard let last = currentState.lastReviewedAt else { return 0 }
            let seconds = input.reviewedAt.timeIntervalSince(last)
            return max(0, Int((seconds / 86_400.0).rounded()))
        }()

        let eventDraft = ReviewEventDraft(
            deckID: input.deckID,
            cardID: input.cardID,
            rating: rating,
            schedulerKind: .fsrs,
            schedulerVersion: Self.schedulerVersion,
            reviewedAt: input.reviewedAt,
            elapsedDays: elapsedDays,
            previousState: input.currentState,
            resultingState: next
        )

        return ReviewSchedulingResult(nextState: next, eventDraft: eventDraft)
    }

    // MARK: - Simple heuristic scheduler

    private func nextState(
        from snapshot: ReviewStateSnapshot,
        rating: ReviewRating,
        reviewedAt: Date
    ) -> ReviewStateSnapshot {
        // Parameters for simple intervals (in days)
        let againInterval = 0
        let hardInterval = 1
        let goodInterval = max(1, snapshot.scheduledDays > 0 ? Int(Double(snapshot.scheduledDays) * 1.5) : 2)
        let easyInterval = max(1, snapshot.scheduledDays > 0 ? Int(Double(snapshot.scheduledDays) * 2.5) : 4)

        // Determine next phase and interval
        let (nextPhase, intervalDays): (ReviewPhase, Int) = {
            switch (snapshot.phase, rating) {
            case (_, .again):
                // Move to relearning on failure
                return (.relearning, againInterval)
            case (.new, .hard):
                return (.learning, hardInterval)
            case (.new, .good):
                return (.learning, goodInterval)
            case (.new, .easy):
                return (.review, easyInterval)
            case (.learning, .hard):
                return (.learning, hardInterval)
            case (.learning, .good):
                return (.review, goodInterval)
            case (.learning, .easy):
                return (.review, easyInterval)
            case (.review, .hard):
                return (.review, hardInterval)
            case (.review, .good):
                return (.review, goodInterval)
            case (.review, .easy):
                return (.review, easyInterval)
            case (.relearning, .hard):
                return (.relearning, hardInterval)
            case (.relearning, .good):
                return (.review, goodInterval)
            case (.relearning, .easy):
                return (.review, easyInterval)
            }
        }()

        let dueAt = Calendar.current.date(byAdding: .day, value: intervalDays, to: reviewedAt) ?? reviewedAt

        // Update simple difficulty/stability heuristics
        let nextDifficulty: Double = {
            let base = snapshot.difficulty ?? 0.0
            switch rating {
            case .again: return max(0.0, base - 0.2)
            case .hard:  return min(10.0, max(0.0, base - 0.05))
            case .good:  return min(10.0, base + 0.05)
            case .easy:  return min(10.0, base + 0.1)
            }
        }()

        let nextStability: Double = {
            let base = snapshot.stability ?? 0.0
            switch rating {
            case .again: return max(0.0, base * 0.8)
            case .hard:  return base * 0.95
            case .good:  return base * 1.10 + 1.0
            case .easy:  return base * 1.25 + 2.0
            }
        }()

        let nextReps = snapshot.reps + 1
        let nextLapses = snapshot.lapses + (rating == .again ? 1 : 0)

        return ReviewStateSnapshot(
            phase: nextPhase,
            dueAt: dueAt,
            learningStepIndex: snapshot.learningStepIndex, // keep as-is for MVP
            isBuried: false,
            buriedUntil: nil,
            isSuspended: false,
            stability: nextStability,
            difficulty: nextDifficulty,
            elapsedDays: 0, // computed dynamically elsewhere if needed
            scheduledDays: intervalDays,
            reps: nextReps,
            lapses: nextLapses,
            lastReviewedAt: reviewedAt
        )
    }
}

// Keep the public alias so other code can refer to FSRSScheduler
typealias FSRSScheduler = FSRSSchedulerService
