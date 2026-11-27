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
        limit: Int? = nil,
        shuffleSeed: Int = 0,
        dayStartHour: Int = FSRSSchedulerService.defaultDayStartHour
    ) throws -> [PracticeQueueItem] {
        let cards = try context.fetch(FetchDescriptor<Card>())
        let reviewStates = try context.fetch(FetchDescriptor<ReviewState>())
        return queue(
            cards: cards,
            reviewStates: reviewStates,
            deck: deck,
            now: now,
            limit: limit,
            shuffleSeed: shuffleSeed,
            dayStartHour: dayStartHour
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
        limit: Int? = nil,
        shuffleSeed: Int = 0,
        dayStartHour: Int = FSRSSchedulerService.defaultDayStartHour
    ) -> [PracticeQueueItem] {
        guard let deck else { return [] }

        let activeCards = LexiDataService.activeCards(in: cards, for: deck)
        let statesByCardID = canonicalStatesByCardID(reviewStates, deckID: deck.id)

        let items = activeCards.compactMap { card -> PracticeQueueItem? in
            let state = statesByCardID[card.id]
            let kind: PracticeQueueItemKind
            if isDueNow(state, now: now) {
                kind = .due
            } else if isNewAndAvailable(state, now: now) {
                kind = .new
            } else {
                return nil
            }

            return PracticeQueueItem(deckID: deck.id, cardID: card.id, card: card, reviewState: state, kind: kind)
        }
        let ordered = items
            .map { (item: $0, position: position(of: $0, shuffleSeed: shuffleSeed, dayStartHour: dayStartHour)) }
            .sorted { $0.position < $1.position }
            .map(\.item)

        guard let limit else { return ordered }
        return Array(ordered.prefix(limit))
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
        guard let state else { return false }
        guard state.phase != .new else { return false }
        guard isAvailable(state, now: now) else { return false }
        guard let showableAt = showableAt(state) else { return false }
        return showableAt <= now
    }

    /// When a scheduled card can be shown: its due date, except that a card on
    /// a (re)learning step waits a random bit longer, up to a quarter of the
    /// step and 5 minutes at most. Without that, a batch of them comes back in
    /// the order it was rated, and the order gets memorized instead of the
    /// cards (Anki does the same). The stored due date is untouched.
    private static func showableAt(_ state: ReviewState) -> Date? {
        guard let dueAt = state.dueAt else { return nil }
        guard state.phase != .review, let ratedAt = state.lastReviewedAt else { return dueAt }
        let longest = min(max(dueAt.timeIntervalSince(ratedAt), 0) / 4, 300)
        // The same for every look at this review of this card, and different after the next.
        let fraction = Double(UInt(bitPattern: scramble(state.cardID, with: ratedAt)) % 1_000) / 1_000
        return dueAt.addingTimeInterval((longest * fraction).rounded(.down))
    }

    /// A pseudo-random number for a card, steady for as long as the app runs.
    private static func scramble(_ cardID: UUID, with seed: some Hashable) -> Int {
        var hasher = Hasher()
        hasher.combine(seed)
        hasher.combine(cardID)
        return hasher.finalize()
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

        guard let showableAt = showableAt(state) else { return nil }
        guard let burialExpiry else { return showableAt }
        return max(showableAt, burialExpiry)
    }

    private static func isAvailable(_ state: ReviewState, now: Date) -> Bool {
        guard !state.isSuspended else { return false }

        if state.isBuried {
            guard let buriedUntil = state.buriedUntil else { return false }
            return buriedUntil <= now
        }

        return true
    }

    /// Where a card sorts in the queue: cards on a (re)learning step first,
    /// since their timing matters, then review cards, then new ones. Learning
    /// and review cards go longest waiting first, but only roughly (by ten
    /// minutes and by day), and cards that tie are shuffled, as all new cards
    /// are, so they don't come in the same order time after time. The shuffle
    /// depends only on `shuffleSeed`, so the order holds while the queue is
    /// rebuilt after every rating.
    private static func position(
        of item: PracticeQueueItem,
        shuffleSeed: Int,
        dayStartHour: Int
    ) -> (Int, Date, Int) {
        let shuffled = scramble(item.cardID, with: shuffleSeed)
        guard item.kind == .due, let state = item.reviewState, let showableAt = showableAt(state) else {
            return (2, .distantPast, shuffled)
        }
        if state.phase == .review {
            let dayStart = TimeInterval(dayStartHour * 3_600)
            return (1, Calendar.current.startOfDay(for: showableAt.addingTimeInterval(-dayStart)), shuffled)
        }
        let tenMinutes = (showableAt.timeIntervalSinceReferenceDate / 600).rounded(.down)
        return (0, Date(timeIntervalSinceReferenceDate: tenMinutes * 600), shuffled)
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
