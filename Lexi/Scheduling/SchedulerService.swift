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

/// Short interval labels ("10m", "1.5h", "27d", "1.1mo", "1.5y"), following
/// Anki's answer buttons: the largest unit that fits, never weeks, whole
/// minutes and days, one decimal for hours, months and years.
enum ReviewIntervalFormatter {
    enum Unit: String {
        case minutes, hours, days, months, years
    }

    private static let hour: TimeInterval = 3600
    private static let day: TimeInterval = 86_400
    private static let year: TimeInterval = 365 * day
    private static let month: TimeInterval = year / 12

    /// `roundsUp` is for a live countdown: the time left rounds up to a whole
    /// minute (hour, day), so "2m" shows from exactly 120s down to 61s and "1m"
    /// from exactly 60s down to 0. Rating buttons show the interval itself.
    static func string(from reviewedAt: Date, to dueAt: Date, roundsUp: Bool = false) -> String? {
        // Whole seconds, so float noise (59.9999999s) cannot change the label.
        var interval = max(0, dueAt.timeIntervalSince(reviewedAt)).rounded()
        guard interval > 0 else { return nil }
        // A card never comes back sooner than a minute.
        interval = max(interval, 60)
        if roundsUp {
            let unit: TimeInterval = interval < hour ? 60 : interval < day ? hour : day
            interval = (interval / unit).rounded(.up) * unit
        }

        let (unit, amount): (Unit, Double) =
            interval < hour ? (.minutes, interval / 60)
            : interval < day ? (.hours, interval / hour)
            : interval < month ? (.days, interval / day)
            : interval < year ? (.months, interval / month)
            : (.years, interval / year)
        // Minutes and days are whole; the rest keep one decimal.
        let rounded = unit == .minutes || unit == .days ? amount.rounded() : (amount * 10).rounded() / 10
        // Rounding can reach the next unit ("60m", "24h", "12mo"): say "1h", "1d", "1y".
        switch (unit, rounded) {
        case (.minutes, 60...): return AppStrings.shortInterval(.hours, "1")
        case (.hours, 24...): return AppStrings.shortInterval(.days, "1")
        case (.months, 12...): return AppStrings.shortInterval(.years, "1")
        default: return AppStrings.shortInterval(unit, formattedAmount(rounded))
        }
    }

    private static func formattedAmount(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: amount)) ?? "\(amount)"
    }
}

extension ReviewIntervalFormatter {
    /// The moments a countdown to `dueAt` changes its label with `roundsUp`:
    /// each whole minute for the last hour, hour for the last day, then days.
    static func countdownTicks(from now: Date, to dueAt: Date) -> [Date] {
        let steps: [(unit: TimeInterval, count: Int)] = [(60, 60), (3600, 24), (86400, 60)]
        let ticks = steps.flatMap { step in
            (0...step.count).map { dueAt.addingTimeInterval(-Double($0) * step.unit) }
        }
        return [now] + Set(ticks).filter { $0 > now }.sorted()
    }
}
