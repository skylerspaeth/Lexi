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
        let statesByCardID = PracticeQueueService.canonicalStatesByCardID(reviewStates, deckID: deck.id)

        let studied = activeCards.reduce(into: 0) { count, card in
            if isStudied(statesByCardID[card.id]) { count += 1 }
        }

        let total = activeCards.count
        let completion = total > 0 ? Int((Double(studied) / Double(total) * 100).rounded()) : 0

        return DeckPracticeStats(
            cardsStudied: studied,
            newCards: total - studied,
            completionPercentage: completion
        )
    }

    /// A card counts as studied once it has at least one recorded rep.
    static func isStudied(_ state: ReviewState?) -> Bool {
        (state?.reps ?? 0) > 0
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

    /// Decks that haven't been deleted.
    static func totalDecks(decks: [Deck]) -> Int {
        decks.reduce(into: 0) { count, deck in
            if deck.deletedAt == nil { count += 1 }
        }
    }

    /// Active cards across every active deck.
    static func totalCardsAllDecks(cards: [Card], decks: [Deck]) -> Int {
        let deckIDs = Set(decks.filter { $0.deletedAt == nil }.map(\.id))
        return cards.reduce(into: 0) { count, card in
            guard card.deletedAt == nil else { return }
            if deckIDs.contains(card.deck?.id ?? card.deckID) { count += 1 }
        }
    }

    /// Reviews across all decks. A deck imported with its progress keeps its
    /// events' IDs, so a review that exists in two copies of a deck counts once.
    static func totalReviewsAllDecks(reviewEvents: [ReviewEvent]) -> Int {
        uniqueEvents(reviewEvents).count
    }

    /// Time spent across all decks, rounded to whole minutes like
    /// `timeSpentMinutes`, counting each review once like `totalReviewsAllDecks`.
    static func timeSpentMinutesAllDecks(reviewEvents: [ReviewEvent]) -> Int {
        let seconds = uniqueEvents(reviewEvents).reduce(0.0) { $0 + $1.durationSeconds }
        return Int((seconds / 60).rounded())
    }

    private static func uniqueEvents(_ events: [ReviewEvent]) -> [ReviewEvent] {
        var seen = Set<UUID>()
        return events.filter { seen.insert($0.id).inserted }
    }
}
