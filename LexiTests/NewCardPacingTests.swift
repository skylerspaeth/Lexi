//
//  NewCardPacingTests.swift
//  LexiTests
//
//  How many new cards a day brings, which ones, and where they fall among the
//  reviews.
//

import Testing
import Foundation
import SwiftData
@testable import Lexi_Languages

@MainActor
struct NewCardPacingTests {
    /// Noon in the device's time zone, eight hours after the study day began.
    private let noon = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        .addingTimeInterval(12 * 3_600)
    private let day: TimeInterval = 86_400

    @Test func aDayBringsOnlyTheDecksNumberOfNewCards() throws {
        let (context, deck) = try makeDeck()
        let cards = try addNewCards(30, to: deck, in: context)

        #expect(try queue(deck, context).count == 10)
        #expect(try PracticeQueueService.counts(for: deck, in: context, now: noon).dueNow == 10)
        #expect(try PracticeQueueService.heldBackNewCardCount(for: deck, in: context, now: noon) == 20)

        let first = try queue(deck, context)[0].card
        try rate(first, .easy, at: noon, in: context)
        #expect(try queue(deck, context).count == 9)

        for item in try queue(deck, context) {
            try rate(item.card, .easy, at: noon, in: context)
        }
        #expect(try queue(deck, context).isEmpty)
        // The rest arrive when the next study day starts, at 4am.
        #expect(try PracticeQueueService.nextAvailableDate(for: deck, in: context, now: noon) == noon.addingTimeInterval(16 * 3_600))
        #expect(try queue(deck, context, at: noon.addingTimeInterval(day)).count == 10)
        #expect(cards.count == 30)
    }

    @Test func aLearningCardComesBackExactlyWhenItsButtonSaid() throws {
        let (context, deck) = try makeDeck()
        let cards = try addNewCards(5, to: deck, in: context)
        for card in cards { try rate(card, .again, at: noon, in: context) }

        // "1m" means a minute: nothing is ready a second early, and everything is at the minute.
        #expect(try PracticeQueueService.nextAvailableDate(for: deck, in: context, now: noon) == noon.addingTimeInterval(60))
        #expect(try queue(deck, context, at: noon.addingTimeInterval(59)).isEmpty)
        #expect(try queue(deck, context, at: noon.addingTimeInterval(60)).count == 5)
    }

    @Test func todaysNewCardsAreTheSameOnEveryVisitButNotTheirOrder() throws {
        let (context, deck) = try makeDeck()
        try addNewCards(40, to: deck, in: context)

        let first = try queue(deck, context, seed: 1).map(\.cardID)
        let second = try queue(deck, context, seed: 2).map(\.cardID)

        #expect(Set(second) == Set(first))
        #expect(second != first)
        #expect(try queue(deck, context, seed: 1).map(\.cardID) == first)
    }

    /// A word just captured is picked ahead of a big deck's unseen cards, and
    /// so is anything else added recently, however it was added.
    @Test func theMostRecentlyAddedCardsArePickedFirst() throws {
        let (context, deck) = try makeDeck()
        try addNewCards(300, to: deck, in: context)
        let yesterdays = try addNewCards(8, to: deck, createdAt: noon.addingTimeInterval(-day), in: context)
        let todays = try addNewCards(4, to: deck, createdAt: noon.addingTimeInterval(-3_600), in: context)

        let ids = Set(try queue(deck, context).map(\.cardID))

        #expect(ids.count == 10)
        #expect(ids.isSuperset(of: todays.map(\.id)))
        // The other six places go to yesterday's, ahead of everything older.
        #expect(ids.subtracting(todays.map(\.id)).isSubset(of: yesterdays.map(\.id)))
    }

    @Test func importingADeckTakesTheChosenPace() throws {
        let (context, deck) = try makeDeck()
        try addNewCards(3, to: deck, in: context)
        let bundle = try DeckExportService.buildDocument(for: deck, includeProgress: false, includeAudio: false, in: context)

        let imported = try DeckImportService.importDeck(
            from: bundle.document.decks[0], name: "Copy", emoji: "🇷🇺", includeProgress: false,
            newCardsPerDay: 25, in: context
        )

        #expect(imported.newCardsPerDay == 25)
    }

    @Test func learningMoreAddsNewCardsForTodayOnly() throws {
        let (context, deck) = try makeDeck()
        try addNewCards(60, to: deck, in: context)
        for item in try queue(deck, context) {
            try rate(item.card, .easy, at: noon, in: context)
        }

        try LexiDataService.allowMoreNewCards(10, for: deck, in: context, now: noon)
        #expect(try queue(deck, context).count == 10)

        // The daily number lowered below what today has had: still ten more.
        try LexiDataService.setNewCardsPerDay(5, for: deck, in: context)
        try LexiDataService.allowMoreNewCards(10, for: deck, in: context, now: noon)
        #expect(try queue(deck, context).count == 10)

        let tomorrow = noon.addingTimeInterval(day)
        #expect(try queue(deck, context, at: tomorrow).filter { $0.kind == .new }.count == 5)
    }

    @Test func aDeckSetToNoNewCardsStillOffersToLearnMore() throws {
        let (context, deck) = try makeDeck()
        try addNewCards(3, to: deck, in: context)
        try LexiDataService.setNewCardsPerDay(0, for: deck, in: context)

        #expect(try queue(deck, context).isEmpty)
        #expect(try PracticeQueueService.heldBackNewCardCount(for: deck, in: context, now: noon) == 3)
        #expect(try PracticeQueueService.nextAvailableDate(for: deck, in: context, now: noon) == nil)
    }

    @Test(arguments: [
        // reviews, new, expected places of the new cards
        (30, 3, [4, 9, 14]),
        (12, 6, [2, 5, 8, 11, 14, 17]),
        (5, 5, [1, 3, 5, 7, 9]),
        (3, 6, [1, 3, 5, 6, 7, 8]),
        (0, 4, [0, 1, 2, 3]),
        (6, 0, [Int]())
    ])
    func newCardsAreSpreadAmongTheReviews(reviews: Int, new: Int, places: [Int]) throws {
        let (context, deck) = try makeDeck()
        try addReviewCards(reviews, to: deck, in: context)
        try addNewCards(new, to: deck, in: context)

        let kinds = try queue(deck, context).map(\.kind)

        #expect(kinds.count == reviews + new)
        #expect(kinds.indices.filter { kinds[$0] == .new } == places)
    }

    /// The queue is rebuilt after every rating, so the spacing has to come from
    /// what was done today, not from where a card sits in one queue.
    @Test func shortVisitsStillReachNewCards() throws {
        let (context, deck) = try makeDeck()
        try addReviewCards(40, to: deck, in: context)
        try addNewCards(5, to: deck, in: context)

        var shown: [PracticeQueueItemKind] = []
        for visit in 0..<12 {
            let item = try queue(deck, context, seed: visit)[0]
            shown.append(item.kind)
            // Easy graduates a new card, so no learning card gets in the way.
            try rate(item.card, .easy, at: noon.addingTimeInterval(Double(visit)), in: context)
        }

        #expect(shown.indices.filter { shown[$0] == .new } == [4, 9])
    }

    @Test func historyCountsTodaysNewCardsAndTheReviewsSinceTheLast() {
        let deckID = UUID(), repeated = UUID()
        let dayStart = PracticeQueueService.startOfStudyDay(noon, dayStartHour: 4)
        func event(_ phase: ReviewPhase, after seconds: TimeInterval, card: UUID = UUID(), deck: UUID? = nil) -> ReviewEvent {
            ReviewEvent(
                deckID: deck ?? deckID, cardID: card, rating: .good,
                reviewedAt: dayStart.addingTimeInterval(seconds),
                previousState: ReviewStateSnapshot(phase: phase)
            )
        }
        let events = [
            event(.new, after: -1),
            event(.review, after: 1),
            event(.new, after: 2, card: repeated),
            event(.review, after: 3),
            event(.learning, after: 4, card: repeated),
            // The same card introduced on two devices counts once.
            event(.new, after: 5, card: repeated),
            event(.relearning, after: 6),
            event(.review, after: 7),
            event(.new, after: 8, deck: UUID())
        ]

        #expect(dayStart == noon.addingTimeInterval(-8 * 3_600))
        #expect(PracticeQueueService.history(of: events.reversed(), deckID: deckID, since: dayStart)
            == PracticeDayHistory(introducedCount: 1, reviewsSinceNewCard: 2))
    }

    /// The number on "Learn More New Cards" is the held-back count capped at 10,
    /// and tapping it must bring in exactly that many.
    @Test func learnMoreBringsInExactlyTheNumberItOffers() throws {
        let (context, deck) = try makeDeck()
        try addNewCards(22, to: deck, in: context)
        for item in try queue(deck, context) {
            try rate(item.card, .easy, at: noon, in: context)
        }

        // 22 cards, 10 done today: 12 are held back, so it offers 10.
        var held = try PracticeQueueService.heldBackNewCardCount(for: deck, in: context, now: noon)
        #expect(held == 12)
        try LexiDataService.allowMoreNewCards(10, for: deck, in: context, now: noon)
        #expect(try queue(deck, context).count == min(10, held))

        // Then 2 are left: it offers 2, and brings in 2.
        for item in try queue(deck, context) {
            try rate(item.card, .easy, at: noon, in: context)
        }
        held = try PracticeQueueService.heldBackNewCardCount(for: deck, in: context, now: noon)
        #expect(held == 2)
        try LexiDataService.allowMoreNewCards(10, for: deck, in: context, now: noon)
        #expect(try queue(deck, context).count == min(10, held))

        for item in try queue(deck, context) {
            try rate(item.card, .easy, at: noon, in: context)
        }
        #expect(try PracticeQueueService.heldBackNewCardCount(for: deck, in: context, now: noon) == 0)
    }

    // MARK: - Helpers

    private func makeDeck() throws -> (ModelContext, Deck) {
        let context = ModelContext(try LexiModelContainer.make(isStoredInMemoryOnly: true))
        return (context, try LexiDataService.createDeck(name: "Russian", emoji: "🇷🇺", in: context))
    }

    @discardableResult
    private func addNewCards(_ count: Int, to deck: Deck, createdAt: Date? = nil, in context: ModelContext) throws -> [Card] {
        try (0..<count).map { index in
            let card = try LexiDataService.createCard(front: "\(index)", back: nil, deck: deck, in: context)
            card.createdAt = createdAt ?? noon.addingTimeInterval(-30 * day)
            return card
        }
    }

    /// Cards reviewed long ago and due now.
    private func addReviewCards(_ count: Int, to deck: Deck, in context: ModelContext) throws {
        for card in try addNewCards(count, to: deck, in: context) {
            try rate(card, .easy, at: noon.addingTimeInterval(-20 * day), in: context)
        }
    }

    private func queue(_ deck: Deck, _ context: ModelContext, at date: Date? = nil, seed: Int = 0) throws -> [PracticeQueueItem] {
        try PracticeQueueService.queue(for: deck, in: context, now: date ?? noon, shuffleSeed: seed)
    }

    private func rate(_ card: Card, _ rating: ReviewRating, at date: Date, in context: ModelContext) throws {
        let state = try context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id }
        try ReviewSessionService.recordReview(card: card, reviewState: state, rating: rating, reviewedAt: date, in: context)
    }
}
