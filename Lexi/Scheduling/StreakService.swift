//
//  StreakService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/14/26.
//

import Foundation

enum StreakService {
    static func currentStreak(
        reviewEvents: [ReviewEvent],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        let practicedDays = Set(reviewEvents.map { calendar.startOfDay(for: $0.reviewedAt) })
        guard !practicedDays.isEmpty else { return 0 }

        var cursor = calendar.startOfDay(for: now)
        if !practicedDays.contains(cursor) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor) else { return 0 }
            cursor = yesterday
        }

        var streak = 0
        while practicedDays.contains(cursor) {
            streak += 1
            guard let previousDay = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previousDay
        }

        return streak
    }
}
