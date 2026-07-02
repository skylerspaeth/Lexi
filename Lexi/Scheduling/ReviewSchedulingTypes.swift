//
//  ReviewSchedulingTypes.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation

nonisolated enum ReviewRating: String, Codable, CaseIterable, Sendable {
    case again
    case hard
    case good
    case easy

    var title: String {
        switch self {
        case .again:
            AppStrings.localized("reviewRating.again.title")
        case .hard:
            AppStrings.localized("reviewRating.hard.title")
        case .good:
            AppStrings.localized("reviewRating.good.title")
        case .easy:
            AppStrings.localized("reviewRating.easy.title")
        }
    }
}

nonisolated enum ReviewPhase: String, Codable, CaseIterable, Sendable {
    case new
    case learning
    case review
    case relearning
}

nonisolated enum SchedulerKind: String, Codable, CaseIterable, Sendable {
    case fsrs
}

nonisolated struct ReviewStateSnapshot: Codable, Equatable, Sendable {
    var phase: ReviewPhase
    var dueAt: Date?
    var learningStepIndex: Int
    var isBuried: Bool
    var buriedUntil: Date?
    var isSuspended: Bool
    var stability: Double?
    var difficulty: Double?
    var elapsedDays: Int
    var scheduledDays: Int
    var reps: Int
    var lapses: Int
    var lastReviewedAt: Date?

    init(
        phase: ReviewPhase = .new,
        dueAt: Date? = nil,
        learningStepIndex: Int = 0,
        isBuried: Bool = false,
        buriedUntil: Date? = nil,
        isSuspended: Bool = false,
        stability: Double? = nil,
        difficulty: Double? = nil,
        elapsedDays: Int = 0,
        scheduledDays: Int = 0,
        reps: Int = 0,
        lapses: Int = 0,
        lastReviewedAt: Date? = nil
    ) {
        self.phase = phase
        self.dueAt = dueAt
        self.learningStepIndex = learningStepIndex
        self.isBuried = isBuried
        self.buriedUntil = buriedUntil
        self.isSuspended = isSuspended
        self.stability = stability
        self.difficulty = difficulty
        self.elapsedDays = elapsedDays
        self.scheduledDays = scheduledDays
        self.reps = reps
        self.lapses = lapses
        self.lastReviewedAt = lastReviewedAt
    }
}

nonisolated struct ReviewSchedulingInput: Sendable {
    var deckID: UUID
    var cardID: UUID
    var currentState: ReviewStateSnapshot?
    var reviewedAt: Date

    init(
        deckID: UUID,
        cardID: UUID,
        currentState: ReviewStateSnapshot? = nil,
        reviewedAt: Date = Date()
    ) {
        self.deckID = deckID
        self.cardID = cardID
        self.currentState = currentState
        self.reviewedAt = reviewedAt
    }
}

nonisolated struct ReviewSchedulingResult: Sendable {
    var nextState: ReviewStateSnapshot
    var eventDraft: ReviewEventDraft
}

nonisolated struct ReviewEventDraft: Sendable {
    var deckID: UUID
    var cardID: UUID
    var rating: ReviewRating
    var schedulerKind: SchedulerKind
    var schedulerVersion: String?
    var reviewedAt: Date
    var elapsedDays: Int
    var previousState: ReviewStateSnapshot?
    var resultingState: ReviewStateSnapshot
}
