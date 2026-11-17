//
//  SchedulerService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 6/8/26.
//

import Foundation

/// Abstraction for a spaced-repetition scheduler service.
///
/// Implementations take the current review state and a user rating,
/// and produce the next state along with a draft ReviewEvent to persist.
nonisolated protocol SpacedRepetitionScheduler: Sendable {
    func scheduleReview(
        input: ReviewSchedulingInput,
        rating: ReviewRating
    ) throws -> ReviewSchedulingResult

    /// Calculates the next due date without persisting a review.
    func previewDueDate(
        input: ReviewSchedulingInput,
        rating: ReviewRating
    ) throws -> Date?
}

extension SpacedRepetitionScheduler {
    nonisolated func previewDueDate(
        input: ReviewSchedulingInput,
        rating: ReviewRating
    ) throws -> Date? {
        try scheduleReview(input: input, rating: rating).nextState.dueAt
    }
}

enum ReviewIntervalFormatter {
    static func string(from reviewedAt: Date, to dueAt: Date) -> String? {
        // Whole seconds: the formatter truncates, so 59.9999999s would read "0m".
        var interval = max(0, dueAt.timeIntervalSince(reviewedAt)).rounded()
        guard interval > 0 else { return nil }
        // Less than a minute left reads "1m", never "0m".
        interval = max(interval, 60)

        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = [.month, .weekOfMonth, .day, .hour, .minute]
        formatter.maximumUnitCount = 1
        formatter.zeroFormattingBehavior = .dropAll
        return formatter.string(from: interval)
    }
}
