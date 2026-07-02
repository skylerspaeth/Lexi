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
}
