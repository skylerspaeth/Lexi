//
//  PracticeQueueService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 6/7/26.
//

import Foundation
import SwiftData

enum PracticeQueueItemKind: Equatable, Sendable {
    case due
    case new
}

struct PracticeQueueItem: Identifiable {
    var id: UUID { cardID }

    let deckID: UUID
    let cardID: UUID
    let card: Card
    let reviewState: ReviewState?
    let kind: PracticeQueueItemKind
}

struct PracticeCounts: Equatable, Sendable {
    var dueNow: Int
    var dueLaterToday: Int
}

enum PracticeQueueService {
    @MainActor
    static func queue(
        for deck: Deck?,
        in context: ModelContext,
        now: Date = Date(),
        limit: Int? = nil
    ) throws -> [PracticeQueueItem] {
        let cards = try context.fetch(FetchDescriptor<Card>())
        let reviewStates = try context.fetch(FetchDescriptor<ReviewState>())
        return queue(
            cards: cards,
            reviewStates: reviewStates,
            deck: deck,
            now: now,
            limit: limit
        )
    }

    @MainActor
    static func counts(
        for deck: Deck?,
        in context: ModelContext,
        now: Date = Date()
    ) throws -> PracticeCounts {
        let cards = try context.fetch(FetchDescriptor<Card>())
        let reviewStates = try context.fetch(FetchDescriptor<ReviewState>())
        return counts(cards: cards, reviewStates: reviewStates, deck: deck, now: now)
    }

    static func queue(
        cards: [Card],
        reviewStates: [ReviewState],
        deck: Deck?,
        now: Date = Date(),
        limit: Int? = nil
    ) -> [PracticeQueueItem] {
        guard let deck else { return [] }

        let activeCards = LexiDataService.activeCards(in: cards, for: deck)
        let statesByCardID = canonicalStatesByCardID(reviewStates, deckID: deck.id)

        let dueItems = activeCards.compactMap { card -> PracticeQueueItem? in
            let state = statesByCardID[card.id]
            guard isDueNow(state, now: now) else { return nil }

            return PracticeQueueItem(
                deckID: deck.id,
                cardID: card.id,
                card: card,
                reviewState: state,
                kind: .due
            )
        }
        .sorted { lhs, rhs in
            compareDue(lhs: lhs, rhs: rhs)
        }

        let newItems = activeCards.compactMap { card -> PracticeQueueItem? in
            let state = statesByCardID[card.id]
            guard isNewAndAvailable(state, now: now) else { return nil }

            return PracticeQueueItem(
                deckID: deck.id,
                cardID: card.id,
                card: card,
                reviewState: state,
                kind: .new
            )
        }
        .sorted { lhs, rhs in
            compareNew(lhs: lhs, rhs: rhs)
        }

        let items = dueItems + newItems
        guard let limit else { return items }
        return Array(items.prefix(limit))
    }

    /// When the next card that isn't available now becomes available, if any.
    /// Practice waits for this when its queue is empty.
    @MainActor
    static func nextAvailableDate(
        for deck: Deck?,
        in context: ModelContext,
        now: Date = Date()
    ) throws -> Date? {
        guard let deck else { return nil }
        let cards = LexiDataService.activeCards(in: try context.fetch(FetchDescriptor<Card>()), for: deck)
        let states = canonicalStatesByCardID(try context.fetch(FetchDescriptor<ReviewState>()), deckID: deck.id)
        return cards.compactMap { nextAvailableAt(states[$0.id], now: now) }.filter { $0 > now }.min()
    }

    static func counts(
        cards: [Card],
        reviewStates: [ReviewState],
        deck: Deck?,
        now: Date = Date()
    ) -> PracticeCounts {
        guard let deck else { return PracticeCounts(dueNow: 0, dueLaterToday: 0) }

        let activeCards = LexiDataService.activeCards(in: cards, for: deck)
        let statesByCardID = canonicalStatesByCardID(reviewStates, deckID: deck.id)
        let endOfToday = Calendar.current.endOfDay(for: now)

        // One pass, no queue items built or sorted: Home recomputes this on a
        // timer, so it has to stay cheap on large decks. `dueNow` is exactly the
        // size `queue(...)` would return (due cards plus new cards).
        var dueNow = 0
        var dueLaterToday = 0
        for card in activeCards {
            let state = statesByCardID[card.id]

            if countsAsDueNow(state, now: now) {
                dueNow += 1
            }

            if isDueLaterToday(state, now: now, endOfToday: endOfToday) {
                dueLaterToday += 1
            }
        }

        return PracticeCounts(dueNow: dueNow, dueLaterToday: dueLaterToday)
    }

    /// Whether the card is in the "due now" count: due for review, or new and
    /// available. The same rule the practice queue uses.
    static func countsAsDueNow(_ state: ReviewState?, now: Date) -> Bool {
        isDueNow(state, now: now) || isNewAndAvailable(state, now: now)
    }

    /// Whether the card becomes available after `now` but before the end of
    /// the day.
    static func isDueLaterToday(_ state: ReviewState?, now: Date, endOfToday: Date) -> Bool {
        guard let availableAt = nextAvailableAt(state, now: now) else { return false }
        return availableAt > now && availableAt <= endOfToday
    }

    static func endOfToday(now: Date) -> Date {
        Calendar.current.endOfDay(for: now)
    }

    /// The live state that counts for each card: the canonical one when sync
    /// has left a card with several (`ReviewState.isCanonical`).
    static func canonicalStatesByCardID(
        _ states: [ReviewState],
        deckID: UUID
    ) -> [UUID: ReviewState] {
        var canonical: [UUID: ReviewState] = [:]
        for state in states where state.deckID == deckID && state.deletedAt == nil {
            if let existing = canonical[state.cardID], ReviewState.isCanonical(existing, over: state) { continue }
            canonical[state.cardID] = state
        }
        return canonical
    }

    private static func isDueNow(_ state: ReviewState?, now: Date) -> Bool {
        isDue(state, through: now, now: now)
    }

    private static func isDue(_ state: ReviewState?, through dueThreshold: Date, now: Date) -> Bool {
        guard let state else { return false }
        guard state.phase != .new else { return false }
        guard isAvailable(state, now: now) else { return false }
        guard let dueAt = state.dueAt else { return false }
        return dueAt <= dueThreshold
    }

    private static func isNewAndAvailable(_ state: ReviewState?, now: Date) -> Bool {
        guard let state else { return true }
        guard state.phase == .new else { return false }
        return isAvailable(state, now: now)
    }

    private static func nextAvailableAt(_ state: ReviewState?, now: Date) -> Date? {
        guard let state else { return now }
        guard !state.isSuspended else { return nil }

        let burialExpiry: Date?
        if state.isBuried {
            guard let buriedUntil = state.buriedUntil else { return nil }
            burialExpiry = buriedUntil
        } else {
            burialExpiry = nil
        }

        if state.phase == .new {
            return burialExpiry ?? now
        }

        guard let dueAt = state.dueAt else { return nil }
        guard let burialExpiry else { return dueAt }
        return max(dueAt, burialExpiry)
    }

    private static func isAvailable(_ state: ReviewState, now: Date) -> Bool {
        guard !state.isSuspended else { return false }

        if state.isBuried {
            guard let buriedUntil = state.buriedUntil else { return false }
            return buriedUntil <= now
        }

        return true
    }

    private static func compareDue(lhs: PracticeQueueItem, rhs: PracticeQueueItem) -> Bool {
        let lhsDueAt = lhs.reviewState?.dueAt ?? .distantFuture
        let rhsDueAt = rhs.reviewState?.dueAt ?? .distantFuture

        if lhsDueAt != rhsDueAt {
            return lhsDueAt < rhsDueAt
        }

        return compareNew(lhs: lhs, rhs: rhs)
    }

    private static func compareNew(lhs: PracticeQueueItem, rhs: PracticeQueueItem) -> Bool {
        let lhsOrder = lhs.reviewState?.dailyOrder ?? 0
        let rhsOrder = rhs.reviewState?.dailyOrder ?? 0

        if lhsOrder != rhsOrder {
            return lhsOrder < rhsOrder
        }

        return lhs.card.createdAt < rhs.card.createdAt
    }
}

private extension Calendar {
    func endOfDay(for date: Date) -> Date {
        guard let endOfDay = self.date(byAdding: DateComponents(day: 1, second: -1), to: startOfDay(for: date)) else {
            return date
        }

        return endOfDay
    }
}
