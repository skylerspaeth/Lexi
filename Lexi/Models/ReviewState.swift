//
//  ReviewState.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation
import SwiftData

@Model
nonisolated final class ReviewState {
    var id: UUID = UUID()
    var deckID: UUID = UUID()
    var cardID: UUID = UUID()
    var phaseRawValue: String = ReviewPhase.new.rawValue
    var dueAt: Date?
    var learningStepIndex: Int = 0
    var isBuried: Bool = false
    var buriedUntil: Date?
    var isSuspended: Bool = false
    var suspendedAt: Date?
    var dailyOrder: Int = 0
    var stability: Double?
    var difficulty: Double?
    var elapsedDays: Int = 0
    var scheduledDays: Int = 0
    var reps: Int = 0
    var lapses: Int = 0
    var lastReviewedAt: Date?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        deckID: UUID,
        cardID: UUID,
        phase: ReviewPhase = .new,
        dueAt: Date? = nil,
        learningStepIndex: Int = 0,
        isBuried: Bool = false,
        buriedUntil: Date? = nil,
        isSuspended: Bool = false,
        suspendedAt: Date? = nil,
        dailyOrder: Int = 0,
        stability: Double? = nil,
        difficulty: Double? = nil,
        elapsedDays: Int = 0,
        scheduledDays: Int = 0,
        reps: Int = 0,
        lapses: Int = 0,
        lastReviewedAt: Date? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.deckID = deckID
        self.cardID = cardID
        self.phaseRawValue = phase.rawValue
        self.dueAt = dueAt
        self.learningStepIndex = learningStepIndex
        self.isBuried = isBuried
        self.buriedUntil = buriedUntil
        self.isSuspended = isSuspended
        self.suspendedAt = suspendedAt
        self.dailyOrder = dailyOrder
        self.stability = stability
        self.difficulty = difficulty
        self.elapsedDays = elapsedDays
        self.scheduledDays = scheduledDays
        self.reps = reps
        self.lapses = lapses
        self.lastReviewedAt = lastReviewedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    /// Which of a card's states counts when sync has brought in more than one:
    /// the older, by an order every device agrees on. `SyncReconciler` keeps
    /// that one, so what the app is holding is never the one it deletes.
    static func isCanonical(_ lhs: ReviewState, over rhs: ReviewState) -> Bool {
        lhs.createdAt == rhs.createdAt ? lhs.id.uuidString < rhs.id.uuidString : lhs.createdAt < rhs.createdAt
    }

    var phase: ReviewPhase {
        get {
            ReviewPhase(rawValue: phaseRawValue) ?? .new
        }
        set {
            phaseRawValue = newValue.rawValue
            updatedAt = Date()
        }
    }

    var snapshot: ReviewStateSnapshot {
        ReviewStateSnapshot(
            phase: phase,
            dueAt: dueAt,
            learningStepIndex: learningStepIndex,
            isBuried: isBuried,
            buriedUntil: buriedUntil,
            isSuspended: isSuspended,
            stability: stability,
            difficulty: difficulty,
            elapsedDays: elapsedDays,
            scheduledDays: scheduledDays,
            reps: reps,
            lapses: lapses,
            lastReviewedAt: lastReviewedAt
        )
    }

    func apply(_ snapshot: ReviewStateSnapshot, updatedAt: Date = Date()) {
        phaseRawValue = snapshot.phase.rawValue
        dueAt = snapshot.dueAt
        learningStepIndex = snapshot.learningStepIndex
        isBuried = snapshot.isBuried
        buriedUntil = snapshot.buriedUntil
        isSuspended = snapshot.isSuspended
        stability = snapshot.stability
        difficulty = snapshot.difficulty
        elapsedDays = snapshot.elapsedDays
        scheduledDays = snapshot.scheduledDays
        reps = snapshot.reps
        lapses = snapshot.lapses
        lastReviewedAt = snapshot.lastReviewedAt
        self.updatedAt = updatedAt
    }
}
