//
//  ReviewEvent.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation
import SwiftData

@Model
nonisolated final class ReviewEvent {
    var id: UUID = UUID()
    var deckID: UUID = UUID()
    var cardID: UUID = UUID()
    var ratingRawValue: String = ReviewRating.good.rawValue
    var schedulerKindRawValue: String = SchedulerKind.fsrs.rawValue
    var schedulerVersion: String?
    var reviewedAt: Date = Date()
    var elapsedDays: Int = 0
    var previousStateData: Data?
    var resultingStateData: Data?
    var createdAt: Date = Date()
    /// How long the card was on screen before this rating, in seconds. Used
    /// only for the "time spent practicing" home stats — not scheduling.
    var durationSeconds: Double = 0

    init(
        id: UUID = UUID(),
        deckID: UUID,
        cardID: UUID,
        rating: ReviewRating,
        schedulerKind: SchedulerKind = .fsrs,
        schedulerVersion: String? = nil,
        reviewedAt: Date = Date(),
        elapsedDays: Int = 0,
        previousState: ReviewStateSnapshot? = nil,
        resultingState: ReviewStateSnapshot? = nil,
        createdAt: Date = Date(),
        durationSeconds: Double = 0
    ) {
        self.id = id
        self.deckID = deckID
        self.cardID = cardID
        self.ratingRawValue = rating.rawValue
        self.schedulerKindRawValue = schedulerKind.rawValue
        self.schedulerVersion = schedulerVersion
        self.reviewedAt = reviewedAt
        self.elapsedDays = elapsedDays
        self.previousStateData = previousState.map(ModelCoding.encode)
        self.resultingStateData = resultingState.map(ModelCoding.encode)
        self.createdAt = createdAt
        self.durationSeconds = durationSeconds
    }

    convenience init(draft: ReviewEventDraft, createdAt: Date = Date()) {
        self.init(
            deckID: draft.deckID,
            cardID: draft.cardID,
            rating: draft.rating,
            schedulerKind: draft.schedulerKind,
            schedulerVersion: draft.schedulerVersion,
            reviewedAt: draft.reviewedAt,
            elapsedDays: draft.elapsedDays,
            previousState: draft.previousState,
            resultingState: draft.resultingState,
            createdAt: createdAt
        )
    }

    var rating: ReviewRating {
        ReviewRating(rawValue: ratingRawValue) ?? .good
    }

    var schedulerKind: SchedulerKind {
        SchedulerKind(rawValue: schedulerKindRawValue) ?? .fsrs
    }

    var previousState: ReviewStateSnapshot? {
        guard let previousStateData else { return nil }
        return ModelCoding.decode(ReviewStateSnapshot.self, from: previousStateData)
    }

    var resultingState: ReviewStateSnapshot? {
        guard let resultingStateData else { return nil }
        return ModelCoding.decode(ReviewStateSnapshot.self, from: resultingStateData)
    }
}
