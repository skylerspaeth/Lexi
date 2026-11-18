//
//  DeckSwitcherTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 9/18/26.
//

import Testing
import Foundation
import SwiftData
@testable import Lexi_Languages

@MainActor
struct DeckSwitcherOrderingTests {

    @Test func activeDeckComesFirstThenMostRecentlyActive() {
        let now = Date()
        let oldest = Deck(name: "Oldest", emoji: "🅰️", createdAt: now.addingTimeInterval(-300), lastActiveAt: now.addingTimeInterval(-10))
        let middle = Deck(name: "Middle", emoji: "🅱️", createdAt: now.addingTimeInterval(-200), lastActiveAt: now.addingTimeInterval(-50))
        let newest = Deck(name: "Newest", emoji: "🆎", createdAt: now.addingTimeInterval(-100), lastActiveAt: now.addingTimeInterval(-90))

        let ordered = LexiDataService.decksByRecentActivity([newest, oldest, middle], activeDeckID: middle.id)

        #expect(ordered.map(\.name) == ["Middle", "Oldest", "Newest"])
    }

    @Test func neverActivatedDecksFallBackToCreationDateNewestFirst() {
        let now = Date()
        let older = Deck(name: "Older", emoji: "🅰️", createdAt: now.addingTimeInterval(-200))
        let newer = Deck(name: "Newer", emoji: "🅱️", createdAt: now.addingTimeInterval(-100))

        let ordered = LexiDataService.decksByRecentActivity([older, newer], activeDeckID: nil)

        #expect(ordered.map(\.name) == ["Newer", "Older"])
    }

    @Test func activeDeckStaysFirstEvenWithoutAnActivationDate() {
        let now = Date()
        let legacyActive = Deck(name: "Legacy", emoji: "🅰️", createdAt: now.addingTimeInterval(-500))
        let recent = Deck(name: "Recent", emoji: "🅱️", createdAt: now.addingTimeInterval(-10), lastActiveAt: now.addingTimeInterval(-5))

        let ordered = LexiDataService.decksByRecentActivity([recent, legacyActive], activeDeckID: legacyActive.id)

        #expect(ordered.first?.name == "Legacy")
    }

    @Test func deletedDecksAreExcluded() {
        let live = Deck(name: "Live", emoji: "🅰️")
        let deleted = Deck(name: "Deleted", emoji: "🅱️", deletedAt: Date())

        let ordered = LexiDataService.decksByRecentActivity([deleted, live], activeDeckID: nil)

        #expect(ordered.map(\.name) == ["Live"])
    }

    @Test func orderingIsDeterministicForIdenticalTimestamps() {
        let date = Date()
        let first = Deck(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, name: "A", emoji: "🅰️", createdAt: date)
        let second = Deck(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, name: "B", emoji: "🅱️", createdAt: date)

        #expect(LexiDataService.decksByRecentActivity([second, first], activeDeckID: nil).map(\.name) == ["A", "B"])
        #expect(LexiDataService.decksByRecentActivity([first, second], activeDeckID: nil).map(\.name) == ["A", "B"])
    }

    @Test func switchingDeckRecordsWhenItBecameActiveWithoutTouchingUpdatedAt() throws {
        let context = try makeContext()
        let spanish = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        _ = try LexiDataService.createDeck(name: "Japanese", emoji: "🇯🇵", in: context)
        let updatedAtBeforeSwitch = spanish.updatedAt

        try LexiDataService.setActiveDeck(spanish, in: context)

        let decks = try context.fetch(FetchDescriptor<Deck>())
        let settings = try #require(try context.fetch(FetchDescriptor<AppSettings>()).first)
        let ordered = LexiDataService.decksByRecentActivity(decks, activeDeckID: settings.activeDeckID)

        #expect(ordered.map(\.name) == ["Spanish", "Japanese"])
        #expect(spanish.lastActiveAt != nil)
        #expect(spanish.updatedAt == updatedAtBeforeSwitch)
    }

    @Test func creatingADeckMarksItActive() throws {
        let context = try makeContext()

        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)

        #expect(deck.lastActiveAt != nil)
    }

    @Test func deletingTheActiveDeckActivatesTheMostRecentlyActiveRemainingOne() throws {
        let context = try makeContext()
        let older = try LexiDataService.createDeck(name: "Older", emoji: "🅰️", in: context)
        let recent = try LexiDataService.createDeck(name: "Recent", emoji: "🅱️", in: context)
        let doomed = try LexiDataService.createDeck(name: "Doomed", emoji: "🆎", in: context)
        older.lastActiveAt = Date().addingTimeInterval(-1_000)
        recent.lastActiveAt = Date().addingTimeInterval(-10)

        try LexiDataService.deleteDeck(doomed, in: context)

        let settings = try #require(try context.fetch(FetchDescriptor<AppSettings>()).first)
        #expect(settings.activeDeckID == recent.id)
    }

    @Test func bootstrapStampsTheActiveDeckOfAStoreThatPredatesActivationDates() throws {
        let context = try makeContext()
        let now = Date()
        let current = Deck(name: "Current", emoji: "🅰️", createdAt: now.addingTimeInterval(-500))
        let newerUntouched = Deck(name: "Newer", emoji: "🅱️", createdAt: now.addingTimeInterval(-10))
        context.insert(current)
        context.insert(newerUntouched)
        let settings = try LexiDataService.settings(in: context)
        settings.activeDeckID = current.id

        try LexiDataService.ensureDefaultData(in: context)

        #expect(current.lastActiveAt != nil)
        #expect(newerUntouched.lastActiveAt == nil)
        #expect(LexiDataService.decksByRecentActivity([newerUntouched, current], activeDeckID: current.id).first?.name == "Current")

        // Later launches leave an existing date alone.
        let stamped = current.lastActiveAt
        try LexiDataService.ensureDefaultData(in: context)
        #expect(current.lastActiveAt == stamped)
    }

    private func makeContext() throws -> ModelContext {
        ModelContext(try LexiModelContainer.make(isStoredInMemoryOnly: true))
    }
}
