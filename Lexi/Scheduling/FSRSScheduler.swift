//
//  FSRSScheduler.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation

nonisolated enum SchedulingError: Error, Equatable {
    case fsrsPackageNotIntegrated
}

nonisolated struct FSRSScheduler: ReviewScheduling {
    func scheduleReview(
        input: ReviewSchedulingInput,
        rating: ReviewRating
    ) throws -> ReviewSchedulingResult {
        throw SchedulingError.fsrsPackageNotIntegrated
    }
}
