//
//  DeckPickerTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 9/18/26.
//

import Testing
import CoreGraphics
import Foundation
import SwiftData
@testable import Lexi_Languages

@MainActor
struct DeckPickerOrderingTests {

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

@MainActor
struct DeckPickerTrackerTests {
    private let deckA = UUID()
    private let deckB = UUID()
    private let start = CGPoint(x: 50, y: 90)

    /// Popover at x 10...330, y 70...190, with tiles at 20...104 and 108...192.
    private func makeTracker() -> DeckPickerTracker {
        let tracker = DeckPickerTracker()
        tracker.setVisibleFrame(CGRect(x: 10, y: 70, width: 320, height: 120))
        tracker.setFrame(CGRect(x: 20, y: 80, width: 84, height: 100), for: .deck(deckA))
        tracker.setFrame(CGRect(x: 108, y: 80, width: 84, height: 100), for: .deck(deckB))
        return tracker
    }

    @Test func releasingWithoutSlidingIsATapEvenIfTheFingerIsOverATile() {
        let tracker = makeTracker()
        tracker.begin()
        // The popover opens under the finger, so `start` is over deck A.
        tracker.move(to: start, from: start)
        tracker.move(to: CGPoint(x: 53, y: 92), from: start)

        #expect(tracker.hovered == nil)
        #expect(tracker.end() == .tap)
    }

    @Test func slidingOntoATileAndReleasingSelectsIt() {
        let tracker = makeTracker()
        tracker.begin()
        tracker.move(to: CGPoint(x: 150, y: 130), from: start)

        #expect(tracker.hovered == .deck(deckB))
        #expect(tracker.end() == .select(.deck(deckB)))
    }

    @Test func hoverCoversTheWholeColumnAndTheGapBetweenTiles() {
        let tracker = makeTracker()
        tracker.begin()

        tracker.move(to: CGPoint(x: 60, y: 75), from: start)
        #expect(tracker.hovered == .deck(deckA))

        // The 4pt gap between the tiles belongs to one of them, not nothing.
        tracker.move(to: CGPoint(x: 106, y: 130), from: start)
        #expect(tracker.hovered != nil)
    }

    @Test func slidingAndReleasingOffThePopoverDismisses() {
        let tracker = makeTracker()
        tracker.begin()
        tracker.move(to: CGPoint(x: 150, y: 130), from: start)
        tracker.move(to: CGPoint(x: 150, y: 500), from: start)

        #expect(tracker.hovered == nil)
        #expect(tracker.end() == .dismiss)
    }

    @Test func endingResetsSoTheNextTouchStartsClean() {
        let tracker = makeTracker()
        tracker.begin()
        tracker.move(to: CGPoint(x: 150, y: 130), from: start)
        _ = tracker.end()

        #expect(!tracker.isTracking)
        #expect(tracker.hovered == nil)

        tracker.begin()
        #expect(tracker.end() == .tap)
    }

    @Test func autoScrollOnlyEngagesNearTheEdgesOfThePopover() {
        let tracker = makeTracker()
        tracker.begin()

        tracker.move(to: CGPoint(x: 170, y: 130), from: start)
        #expect(tracker.autoScrollVelocity == 0)

        tracker.move(to: CGPoint(x: 325, y: 130), from: start)
        #expect(tracker.autoScrollVelocity > 0)

        tracker.move(to: CGPoint(x: 15, y: 130), from: start)
        #expect(tracker.autoScrollVelocity < 0)

        tracker.move(to: CGPoint(x: 325, y: 400), from: start)
        #expect(tracker.autoScrollVelocity == 0)
    }
}
