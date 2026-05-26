//
//  ReviewScheduling.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

nonisolated protocol ReviewScheduling {
    func scheduleReview(
        input: ReviewSchedulingInput,
        rating: ReviewRating
    ) throws -> ReviewSchedulingResult
}
