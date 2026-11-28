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

/// What has been practiced in a deck since the study day began, which the pacing
/// of new cards depends on.
struct PracticeDayHistory: Equatable, Sendable {
    var introducedCount = 0
    var reviewsSinceNewCard = 0
}

enum PracticeQueueService {
    /// One new card is shown after this many reviews, or more often when there
    /// are too few reviews for that.
    static let reviewsPerNewCard = 4

    @MainActor
    static func queue(
        for deck: Deck?,
        in context: ModelContext,
        now: Date = Date(),
        shuffleSeed: Int = 0
    ) throws -> [PracticeQueueItem] {
        let today = try today(for: deck, in: context, now: now)
        return queue(
            cards: try context.fetch(FetchDescriptor<Card>()),
            reviewStates: try context.fetch(FetchDescriptor<ReviewState>()),
            reviewEvents: today.events,
            deck: deck,
            now: now,
            shuffleSeed: shuffleSeed,
            dayStartHour: today.dayStartHour
        )
    }

    @MainActor
    static func counts(
        for deck: Deck?,
        in context: ModelContext,
        now: Date = Date()
    ) throws -> PracticeCounts {
        let today = try today(for: deck, in: context, now: now)
        return counts(
            cards: try context.fetch(FetchDescriptor<Card>()),
            reviewStates: try context.fetch(FetchDescriptor<ReviewState>()),
            reviewEvents: today.events,
            deck: deck,
            now: now,
            dayStartHour: today.dayStartHour
        )
    }

    /// Learning cards that are ready come first, then the ready reviews with
    /// today's new cards among them. README, "Practice order", explains it.
    static func queue(
        cards: [Card],
        reviewStates: [ReviewState],
        reviewEvents: [ReviewEvent] = [],
        deck: Deck?,
        now: Date = Date(),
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

        let due = items.filter { $0.kind == .due }
            .sorted { position(of: $0, shuffleSeed: shuffleSeed) < position(of: $1, shuffleSeed: shuffleSeed) }
        let learning = due.prefix { $0.reviewState?.phase != .review }

        let dayStart = startOfStudyDay(now, dayStartHour: dayStartHour)
        let history = history(of: reviewEvents, deckID: deck.id, since: dayStart)
        // Today's new cards are the most recently added, so a word just
        // captured isn't lost behind a large deck. Among cards added the same
        // study day the pick is random but holds all day, so every screen
        // agrees. The order they then come in is shuffled like any other.
        let new = items.filter { $0.kind == .new }
            .map { item in
                let added = startOfStudyDay(item.card.createdAt, dayStartHour: dayStartHour)
                return (item: item, rank: (-added.timeIntervalSinceReferenceDate, scramble(item.cardID, with: bits(dayStart))))
            }
            .sorted { $0.rank < $1.rank }
            .prefix(newCardAllowance(for: deck, history: history, since: dayStart))
            .map(\.item)
            .sorted { position(of: $0, shuffleSeed: shuffleSeed) < position(of: $1, shuffleSeed: shuffleSeed) }

        return learning + interleave(
            new,
            into: Array(due.dropFirst(learning.count)),
            reviewsSinceNewCard: history.reviewsSinceNewCard
        )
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
        var dates = cards.compactMap { nextAvailableAt(states[$0.id], now: now) }.filter { $0 > now }
        // New cards held back by today's limit arrive with the next study day.
        if deck.newCardsPerDay > 0, try heldBackNewCardCount(for: deck, in: context, now: now) > 0 {
            let dayStartHour = try today(for: deck, in: context, now: now).dayStartHour
            let dayStart = startOfStudyDay(now, dayStartHour: dayStartHour)
            dates += [Calendar.current.date(byAdding: .day, value: 1, to: dayStart)].compactMap { $0 }
        }
        return dates.min()
    }

    /// The deck's new cards that today's limit is keeping out of Practice.
    @MainActor
    static func heldBackNewCardCount(
        for deck: Deck?,
        in context: ModelContext,
        now: Date = Date()
    ) throws -> Int {
        guard let deck else { return 0 }
        let today = try today(for: deck, in: context, now: now)
        let dayStart = startOfStudyDay(now, dayStartHour: today.dayStartHour)
        let states = canonicalStatesByCardID(try context.fetch(FetchDescriptor<ReviewState>()), deckID: deck.id)
        let waiting = LexiDataService.activeCards(in: try context.fetch(FetchDescriptor<Card>()), for: deck)
            .filter { isNewAndAvailable(states[$0.id], now: now) }
            .count
        let history = history(of: today.events, deckID: deck.id, since: dayStart)
        return max(0, waiting - newCardAllowance(for: deck, history: history, since: dayStart))
    }

    /// When the study day `now` falls in began: study days turn at "Next Day
    /// Starts At", as they do for the scheduler.
    static func startOfStudyDay(_ now: Date, dayStartHour: Int) -> Date {
        let shift = TimeInterval(dayStartHour * 3_600)
        return Calendar.current.startOfDay(for: now.addingTimeInterval(-shift)).addingTimeInterval(shift)
    }

    static func history(of events: [ReviewEvent], deckID: UUID, since dayStart: Date) -> PracticeDayHistory {
        var introduced: Set<UUID> = []
        var reviewsSinceNewCard = 0
        let today = events.filter { $0.deckID == deckID && $0.reviewedAt >= dayStart }
        for event in today.sorted(by: { ReviewReplayService.isReplayedBefore($0, $1) }) {
            switch event.previousState?.phase ?? .new {
            case .new:
                if introduced.insert(event.cardID).inserted { reviewsSinceNewCard = 0 }
            case .review:
                reviewsSinceNewCard += 1
            case .learning, .relearning:
                break
            }
        }
        return PracticeDayHistory(introducedCount: introduced.count, reviewsSinceNewCard: reviewsSinceNewCard)
    }

    /// Today's events in the deck, and the hour its study days turn at.
    @MainActor
    static func today(
        for deck: Deck?,
        in context: ModelContext,
        now: Date = Date()
    ) throws -> (events: [ReviewEvent], dayStartHour: Int) {
        let settings = LexiDataService.canonicalSettings(try context.fetch(FetchDescriptor<AppSettings>()))
        let dayStartHour = settings?.dayStartHour ?? FSRSSchedulerService.defaultDayStartHour
        guard let deckID = deck?.id else { return ([], dayStartHour) }
        let dayStart = startOfStudyDay(now, dayStartHour: dayStartHour)
        let events = try context.fetch(FetchDescriptor<ReviewEvent>(
            predicate: #Predicate { $0.deckID == deckID && $0.reviewedAt >= dayStart }
        ))
        return (events, dayStartHour)
    }

    private static func newCardAllowance(for deck: Deck, history: PracticeDayHistory, since dayStart: Date) -> Int {
        let extra = (deck.extraNewCardsGrantedAt ?? .distantPast) >= dayStart ? deck.extraNewCards : 0
        return max(0, deck.newCardsPerDay + extra - history.introducedCount)
    }

    /// Puts a new card after every `reviewsPerNewCard` reviews, counting those
    /// done today since the last new one, so short sessions reach new cards too.
    /// With fewer reviews than that per new card they come closer together, and
    /// whatever is left when the reviews run out goes at the end.
    private static func interleave(
        _ newCards: [PracticeQueueItem],
        into reviews: [PracticeQueueItem],
        reviewsSinceNewCard: Int
    ) -> [PracticeQueueItem] {
        let gap = min(reviewsPerNewCard, max(1, reviews.count / max(newCards.count, 1)))
        var items: [PracticeQueueItem] = []
        var taken = 0
        for (index, card) in newCards.enumerated() {
            let end = min(max(0, gap - reviewsSinceNewCard) + index * gap, reviews.count)
            items += reviews[taken..<end]
            items.append(card)
            taken = end
        }
        return items + reviews[taken...]
    }

    static func counts(
        cards: [Card],
        reviewStates: [ReviewState],
        reviewEvents: [ReviewEvent] = [],
        deck: Deck?,
        now: Date = Date(),
        dayStartHour: Int = FSRSSchedulerService.defaultDayStartHour
    ) -> PracticeCounts {
        guard let deck else { return PracticeCounts(dueNow: 0, dueLaterToday: 0) }

        let activeCards = LexiDataService.activeCards(in: cards, for: deck)
        let statesByCardID = canonicalStatesByCardID(reviewStates, deckID: deck.id)
        let endOfToday = Calendar.current.endOfDay(for: now)

        // One pass, no queue items built or sorted: Home recomputes this on a
        // timer, so it has to stay cheap on large decks. `dueNow` is exactly the
        // size `queue(...)` would return (due cards plus today's new cards).
        var dueNow = 0
        var newCards = 0
        var dueLaterToday = 0
        for card in activeCards {
            let state = statesByCardID[card.id]

            if isDueNow(state, now: now) {
                dueNow += 1
            } else if isNewAndAvailable(state, now: now) {
                newCards += 1
            }

            if isDueLaterToday(state, now: now, endOfToday: endOfToday) {
                dueLaterToday += 1
            }
        }

        let dayStart = startOfStudyDay(now, dayStartHour: dayStartHour)
        let history = history(of: reviewEvents, deckID: deck.id, since: dayStart)
        dueNow += min(newCards, newCardAllowance(for: deck, history: history, since: dayStart))

        return PracticeCounts(dueNow: dueNow, dueLaterToday: dueLaterToday)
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

    /// When a scheduled card can be shown, a random bit off its due date, or a
    /// batch would come back in the order it was rated and the order would get
    /// memorized instead of the cards. A card on a (re)learning step waits up
    /// to a quarter of the step longer, 5 minutes at most (Anki does the same).
    /// A review card is ready up to an hour early, never late, so practicing at
    /// the same time each day still finds it. The stored due date is untouched.
    private static func showableAt(_ state: ReviewState) -> Date? {
        guard let dueAt = state.dueAt else { return nil }
        guard let ratedAt = state.lastReviewedAt else { return dueAt }
        let isReview = state.phase == .review
        let longest = min(max(dueAt.timeIntervalSince(ratedAt), 0) / 4, isReview ? 3_600 : 300)
        // The same for every look at this review of this card, and different after the next.
        let fraction = Double(scramble(state.cardID, with: bits(ratedAt)) % 1_000) / 1_000
        let offset = (longest * fraction).rounded(.down)
        return dueAt.addingTimeInterval(isReview ? -offset : offset)
    }

    /// A pseudo-random number for a card and a seed. Unlike `Hasher`, it is the
    /// same after a relaunch and on every device, so a card that is ready, or
    /// one of today's new ones, stays so.
    private static func scramble(_ cardID: UUID, with seed: UInt64) -> UInt64 {
        var value = withUnsafeBytes(of: cardID.uuid) { bytes in
            bytes.reduce(seed) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
        }
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }

    private static func bits(_ date: Date) -> UInt64 {
        date.timeIntervalSinceReferenceDate.bitPattern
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

    /// Where a due card sorts: cards on a (re)learning step first, since their
    /// timing matters, then review cards. Each group is shuffled, so cards
    /// don't come in the same order time after time. A card's place depends on
    /// `shuffleSeed` and its last review: it holds while the queue is rebuilt
    /// after every rating, and changes once the card has been rated again.
    private static func position(of item: PracticeQueueItem, shuffleSeed: Int) -> (Int, UInt64) {
        let ratedAt = item.reviewState?.lastReviewedAt.map(bits) ?? 0
        let shuffled = scramble(item.cardID, with: UInt64(truncatingIfNeeded: shuffleSeed) ^ ratedAt)
        return (item.reviewState?.phase == .review ? 1 : 0, shuffled)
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
