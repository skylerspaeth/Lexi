//
//  PracticeStatsService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/14/26.
//

import Foundation

struct DeckPracticeStats: Equatable, Sendable {
    var cardsStudied: Int
    var newCards: Int
    var completionPercentage: Int
}

enum PracticeTimeRange {
    case today
    case week
    case allTime

    /// The earliest `reviewedAt` a review event needs to fall on/after to
    /// count for this range, or `nil` for all time.
    func cutoff(now: Date, calendar: Calendar) -> Date? {
        switch self {
        case .today:
            calendar.startOfDay(for: now)
        case .week:
            calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now))
        case .allTime:
            nil
        }
    }
}

enum PracticeStatsService {
    /// Cards studied = active cards with at least one recorded rep. New
    /// cards are the complement. Completion is studied/total as a whole
    /// percentage, matching how `PracticeQueueService` scopes "active" and
    /// "current state" for a deck.
    static func stats(cards: [Card], reviewStates: [ReviewState], deck: Deck?) -> DeckPracticeStats {
        guard let deck else {
            return DeckPracticeStats(cardsStudied: 0, newCards: 0, completionPercentage: 0)
        }

        let activeCards = LexiDataService.activeCards(in: cards, for: deck)
        let statesByCardID = latestStatesByCardID(reviewStates, deckID: deck.id)

        let studied = activeCards.reduce(into: 0) { count, card in
            guard let state = statesByCardID[card.id], state.reps > 0 else { return }
            count += 1
        }

        let total = activeCards.count
        let completion = total > 0 ? Int((Double(studied) / Double(total) * 100).rounded()) : 0

        return DeckPracticeStats(
            cardsStudied: studied,
            newCards: total - studied,
            completionPercentage: completion
        )
    }

    /// Sums `ReviewEvent.durationSeconds` for the deck within the given
    /// range, rounded to the nearest whole minute for tile display.
    static func timeSpentMinutes(
        reviewEvents: [ReviewEvent],
        deck: Deck?,
        range: PracticeTimeRange,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        guard let deck else { return 0 }

        let cutoff = range.cutoff(now: now, calendar: calendar)
        let seconds = reviewEvents.reduce(into: 0.0) { total, event in
            guard event.deckID == deck.id else { return }
            if let cutoff, event.reviewedAt < cutoff { return }
            total += event.durationSeconds
        }

        return Int((seconds / 60).rounded())
    }

    private static func latestStatesByCardID(
        _ states: [ReviewState],
        deckID: UUID
    ) -> [UUID: ReviewState] {
        let activeStates = states
            .filter { $0.deckID == deckID && $0.deletedAt == nil }
            .sorted { $0.updatedAt > $1.updatedAt }

        return activeStates.reduce(into: [UUID: ReviewState]()) { result, state in
            guard result[state.cardID] == nil else { return }
            result[state.cardID] = state
        }
    }
}
