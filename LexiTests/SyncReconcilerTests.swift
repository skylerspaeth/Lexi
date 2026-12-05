//
//  SyncReconcilerTests.swift
//  LexiTests
//
//  What is left in the store after other devices' changes have merged in. The
//  merged states are built by hand, since CloudKit itself cannot run in a test:
//  each test inserts what two devices would have written and checks that
//  `SyncReconciler` leaves one consistent result.
//

import Testing
import Foundation
import SwiftData
@testable import Lexi_Languages

/// 2026-11-02 12:00 UTC.
private let noon = Date(timeIntervalSince1970: 1_793_620_800)
private let hour: TimeInterval = 3_600
private let day: TimeInterval = 86_400

@MainActor
struct SyncReconcilerTests {
    // MARK: - Settings

    @Test func duplicateSettingsCollapseToTheOldest() async throws {
        let context = try makeContext()
        _ = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let oldest = try LexiDataService.settings(in: context)
        oldest.createdAt = noon
        oldest.primaryCardFontSize = 40
        context.insert(AppSettings(primaryCardFontSize: 20, createdAt: noon.addingTimeInterval(hour)))
        context.insert(AppSettings(primaryCardFontSize: 30, createdAt: noon.addingTimeInterval(day)))
        try context.save()

        #expect(try await reconcile(context))

        let remaining = try context.fetch(FetchDescriptor<AppSettings>())
        #expect(remaining.count == 1)
        #expect(remaining.first?.primaryCardFontSize == 40)
    }

    @Test func settingsCreatedAtTheSameInstantTieBreakOnID() async throws {
        let context = try makeContext()
        let low = AppSettings(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, primaryCardFontSize: 21, createdAt: noon)
        let high = AppSettings(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, primaryCardFontSize: 22, createdAt: noon)
        context.insert(high)
        context.insert(low)
        try context.save()

        try await reconcile(context)

        #expect(try context.fetch(FetchDescriptor<AppSettings>()).map(\.primaryCardFontSize) == [21])
    }

    @Test func everyoneReadsTheSameSettingsWhileDuplicatesExist() async throws {
        let context = try makeContext()
        // Inserted newest first, the way a sync can bring them in.
        context.insert(AppSettings(primaryCardFontSize: 30, createdAt: noon + day))
        context.insert(AppSettings(primaryCardFontSize: 20, createdAt: noon + hour))
        context.insert(AppSettings(primaryCardFontSize: 10, createdAt: noon))
        try context.save()

        #expect(try LexiDataService.settings(in: context).primaryCardFontSize == 10)
        #expect(LexiDataService.canonicalSettings(try context.fetch(FetchDescriptor<AppSettings>()).reversed())?.primaryCardFontSize == 10)
    }

    @Test func aDeckSetUpBeforeTheAccountsSettingsArrivedStaysActive() async throws {
        let context = try makeContext()
        let old = try LexiDataService.createDeck(name: "From iCloud", emoji: "🅰️", in: context)
        let new = try LexiDataService.createDeck(name: "Just made", emoji: "🅱️", in: context)
        old.lastActiveAt = noon
        new.lastActiveAt = noon.addingTimeInterval(day)
        // The account's older settings point at the older deck, this device's own at the new one.
        let own = try LexiDataService.settings(in: context)
        own.createdAt = noon.addingTimeInterval(day)
        context.insert(AppSettings(activeDeckID: old.id, primaryCardFontSize: 40, createdAt: noon))
        try context.save()

        try await reconcile(context)

        let settings = try context.fetch(FetchDescriptor<AppSettings>())
        #expect(settings.map(\.primaryCardFontSize) == [40])
        #expect(settings.first?.activeDeckID == new.id)
    }

    @Test func theActiveDeckMovesOffADeckDeletedOnAnotherDevice() async throws {
        let context = try makeContext()
        let kept = try LexiDataService.createDeck(name: "Kept", emoji: "🅰️", in: context)
        let deleted = try LexiDataService.createDeck(name: "Deleted", emoji: "🅱️", in: context)
        // The other device deleted the deck this one has active.
        deleted.deletedAt = noon
        try context.save()
        #expect(try LexiDataService.settings(in: context).activeDeckID == deleted.id)

        try await reconcile(context)

        #expect(try LexiDataService.settings(in: context).activeDeckID == kept.id)
    }

    @Test func anActiveDeckThatHasNotArrivedYetIsNotReplaced() async throws {
        let context = try makeContext()
        let local = try LexiDataService.createDeck(name: "Local", emoji: "🅰️", in: context)
        let notYetSynced = UUID()
        try LexiDataService.settings(in: context).activeDeckID = notYetSynced
        try context.save()

        try await reconcile(context)

        #expect(try LexiDataService.settings(in: context).activeDeckID == notYetSynced)
        #expect(local.deletedAt == nil)
    }

    // MARK: - Review states

    @Test func twoDevicesReviewingTheSameCardEndWithBothReviewsCounted() async throws {
        let fixture = try Fixture()
        let shared = try fixture.reviewTwice()

        // Offline, both devices rate the card from the same state.
        let a = try fixture.event(.good, at: noon + 4 * day, from: shared)
        let b = try fixture.event(.again, at: noon + 4 * day + hour, from: shared)
        fixture.context.insert(a.event)
        fixture.context.insert(b.event)
        // The framework let device B's whole state record win.
        fixture.state.apply(b.state, updatedAt: b.event.reviewedAt)
        try fixture.context.save()

        #expect(try await reconcile(fixture.context))

        let expected = try fixture.chain(of: [fixture.firstTwo, [a.event, b.event]].flatMap { $0 })
        #expect(fixture.state.snapshot == expected)
        #expect(fixture.state.reps == 4)
        #expect(try fixture.states().count == 1)
    }

    @Test func theSameEventsInAnyOrderRebuildTheSameState() async throws {
        func rebuilt(reversed: Bool) async throws -> ReviewStateSnapshot {
            let context = try makeContext()
            let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
            let card = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
            let scheduler = FSRSSchedulerService()
            var previous: ReviewStateSnapshot?
            var events: [ReviewEvent] = []
            for (index, rating) in [ReviewRating.good, .good, .hard, .good, .again].enumerated() {
                let result = try scheduler.scheduleReview(
                    input: ReviewSchedulingInput(deckID: deck.id, cardID: card.id, currentState: previous, reviewedAt: noon + Double(index) * day),
                    rating: rating
                )
                let event = ReviewEvent(draft: result.eventDraft, createdAt: noon)
                event.id = UUID(uuidString: "00000000-0000-0000-0000-00000000000\(index + 1)")!
                events.append(event)
                previous = result.nextState
            }
            for event in reversed ? events.reversed() : events {
                context.insert(event)
            }
            try context.save()
            try await reconcile(context)
            return try #require(context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id }).snapshot
        }

        #expect(try await rebuilt(reversed: false) == rebuilt(reversed: true))
    }

    @Test func aMissingStateIsRebuiltFromTheEvents() async throws {
        let fixture = try Fixture()
        _ = try fixture.reviewTwice()
        let expected = fixture.state.snapshot
        // The card's events arrived, its state record did not.
        fixture.context.delete(fixture.state)
        try fixture.context.save()

        try await reconcile(fixture.context)

        let states = try fixture.states()
        #expect(states.count == 1)
        #expect(states.first?.snapshot == expected)
    }

    @Test func duplicateStatesCollapseToTheOldest() async throws {
        let fixture = try Fixture()
        _ = try fixture.reviewTwice()
        let expected = fixture.state.snapshot
        fixture.state.createdAt = noon
        // Another device made its own state for the same card.
        fixture.context.insert(ReviewState(deckID: fixture.deck.id, cardID: fixture.card.id, createdAt: noon + hour))
        try fixture.context.save()

        try await reconcile(fixture.context)

        let states = try fixture.states()
        #expect(states.map(\.id) == [fixture.state.id])
        #expect(states.first?.snapshot == expected)
    }

    @Test func aStateAheadOfItsEventsIsNotRewound() async throws {
        let fixture = try Fixture()
        _ = try fixture.reviewTwice()
        // More reps than events: it knows something the history does not.
        fixture.state.reps = 9
        try fixture.context.save()

        #expect(try await reconcile(fixture.context) == false)
        #expect(fixture.state.reps == 9)
    }

    @Test func cardsWithoutReviewsKeepTheirNewState() async throws {
        let fixture = try Fixture()
        #expect(try await reconcile(fixture.context) == false)
        #expect(fixture.state.phase == .new)
    }

    // MARK: - Deletions

    @Test func aCardAddedToADeckDeletedElsewhereIsTombstonedWithEverythingOnIt() async throws {
        let fixture = try Fixture()
        let clip = try fixture.addAudio(bytes: 64)
        _ = try fixture.reviewTwice()
        // The other device deleted the deck before this card (and its audio and state) reached it.
        fixture.deck.deletedAt = noon
        try fixture.context.save()

        #expect(try await reconcile(fixture.context))

        #expect(fixture.card.deletedAt == noon)
        #expect(fixture.state.deletedAt == noon)
        #expect(clip.deletedAt == noon)
        #expect(clip.data == nil)
        // Nothing is destroyed: the card, its review history and the state are all still there.
        #expect(try fixture.context.fetch(FetchDescriptor<Card>()).count == 1)
        #expect(try fixture.context.fetch(FetchDescriptor<ReviewEvent>()).count == 2)
    }

    @Test func aDeletedCardTakesItsStateAndAudioWithIt() async throws {
        let fixture = try Fixture()
        let clip = try fixture.addAudio(bytes: 64)
        fixture.card.deletedAt = noon
        try fixture.context.save()

        try await reconcile(fixture.context)

        #expect(fixture.state.deletedAt == noon)
        #expect(clip.deletedAt == noon)
        #expect(fixture.deck.deletedAt == nil)
    }

    @Test func aCardWhoseDeckHasNotArrivedYetIsNotDeleted() async throws {
        let context = try makeContext()
        let orphan = Card(deckID: UUID(), frontText: "hola")
        context.insert(orphan)
        try context.save()

        #expect(try await reconcile(context) == false)
        #expect(orphan.deletedAt == nil)
    }

    // MARK: - Audio

    @Test func twoRecordingsOfOneCardKeepTheNewestAndFreeTheOlder() async throws {
        let fixture = try Fixture()
        let older = try fixture.addAudio(bytes: 100, createdAt: noon)
        let newer = try fixture.addAudio(bytes: 200, createdAt: noon + hour)

        #expect(try await reconcile(fixture.context))

        #expect(older.deletedAt != nil)
        #expect(older.data == nil)
        #expect(newer.deletedAt == nil)
        #expect(newer.data?.count == 200)
        #expect(try CardMediaService.activeAudio(for: fixture.card.id, in: fixture.context)?.id == newer.id)
    }

    @Test func aRecordingThatHasNotDownloadedYetNeverCostsAnotherItsPlace() async throws {
        let fixture = try Fixture()
        let downloaded = try fixture.addAudio(bytes: 100, createdAt: noon)
        // Newer, but its bytes are still on their way.
        let pending = try fixture.addAudio(bytes: 0, createdAt: noon + hour)
        pending.data = nil
        try fixture.context.save()

        try await reconcile(fixture.context)

        #expect(downloaded.deletedAt == nil)
        #expect(pending.deletedAt == nil)
    }

    // MARK: - No-ops

    @Test func healthyDataIsNotTouchedAndNothingIsSaved() async throws {
        let fixture = try Fixture()
        _ = try fixture.reviewTwice()
        _ = try fixture.addAudio(bytes: 64)
        let before = fixture.state.snapshot

        #expect(try await reconcile(fixture.context) == false)
        #expect(!fixture.context.hasChanges)
        #expect(fixture.state.snapshot == before)
    }

    @Test func aSecondPassAfterARepairChangesNothing() async throws {
        let fixture = try Fixture()
        let shared = try fixture.reviewTwice()
        let a = try fixture.event(.good, at: noon + 4 * day, from: shared)
        fixture.context.insert(a.event)
        try fixture.context.save()

        #expect(try await reconcile(fixture.context))
        #expect(try await reconcile(fixture.context) == false)
    }

    @Test func aRatingMadeWhileEventsAreReadIsKept() async throws {
        let fixture = try Fixture()
        let shared = try fixture.reviewTwice()
        let a = try fixture.event(.good, at: noon + 4 * day, from: shared)
        fixture.context.insert(a.event)
        try fixture.context.save()

        let plan = try #require(await SyncReconciler.plan(
            in: fixture.context.container, after: nil, dayStartHour: FSRSSchedulerService.defaultDayStartHour
        ))
        // Rated here before the plan is applied.
        try ReviewSessionService.recordReview(
            card: fixture.card, reviewState: fixture.state, rating: .easy, reviewedAt: noon + 5 * day, in: fixture.context
        )
        let rated = fixture.state.snapshot

        #expect(try SyncReconciler.apply(plan, in: fixture.context).isComplete == false)
        #expect(fixture.state.snapshot == rated)
        // The next pass replays all four.
        #expect(try await reconcile(fixture.context))
        #expect(fixture.state.reps == 4)
    }

    @Test func aRepairTooLargeForOneQueryIsMadeInFull() async throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        // A first sync can bring cards' events before their states.
        for index in 0 ..< 1_200 {
            let card = Card(deckID: deck.id, frontText: "word \(index)")
            context.insert(card)
            context.insert(ReviewEvent(deckID: deck.id, cardID: card.id, rating: .good, reviewedAt: noon))
        }
        try context.save()

        #expect(try await reconcile(context))
        #expect(try context.fetchCount(FetchDescriptor<ReviewState>()) == 1_200)
    }

    // MARK: - Only after something arrives

    @Test func aPassWaitsForSomethingToArriveFromElsewhere() async throws {
        // A context with no author saves like sync's imports.
        let context = try makeContext()
        _ = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let defaults = freshDefaults()
        try await SyncReconciler.reconcile(in: context, defaults: defaults)

        // Lexi's own saves never start a pass, so this duplicate stays...
        context.author = SyncReconciler.localAuthor
        context.insert(AppSettings(primaryCardFontSize: 20, createdAt: noon))
        try context.save()
        #expect(try await SyncReconciler.reconcile(in: context, defaults: defaults) == false)
        #expect(try context.fetch(FetchDescriptor<AppSettings>()).count == 2)

        // ...until something arrives from elsewhere.
        context.author = nil
        context.insert(Deck(name: "French", emoji: "🇫🇷"))
        try context.save()
        #expect(try await SyncReconciler.reconcile(in: context, defaults: defaults))
        #expect(try context.fetch(FetchDescriptor<AppSettings>()).count == 1)
    }

    // MARK: - Fixture

    private func makeContext() throws -> ModelContext {
        ModelContext(try LexiModelContainer.make(isStoredInMemoryOnly: true))
    }

    /// A pass that remembers no earlier one, as each test's store is new.
    @discardableResult
    private func reconcile(_ context: ModelContext) async throws -> Bool {
        try await SyncReconciler.reconcile(in: context, defaults: freshDefaults())
    }

    private func freshDefaults() -> UserDefaults {
        UserDefaults(suiteName: "SyncReconcilerTests-\(UUID().uuidString)")!
    }

    /// A deck with one card, its state, and helpers to write what other devices would have.
    @MainActor private final class Fixture {
        let context: ModelContext
        let deck: Deck
        let card: Card
        let state: ReviewState
        let scheduler = FSRSSchedulerService()
        private(set) var firstTwo: [ReviewEvent] = []

        init() throws {
            let context = ModelContext(try LexiModelContainer.make(isStoredInMemoryOnly: true))
            let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
            let card = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
            self.context = context
            self.deck = deck
            self.card = card
            state = try context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id }!
        }

        /// Two reviews made on this device, the history every device shares.
        func reviewTwice() throws -> ReviewStateSnapshot {
            for (index, rating) in [ReviewRating.good, .good].enumerated() {
                let event = try ReviewSessionService.recordReview(
                    card: card, reviewState: state, rating: rating, reviewedAt: noon + Double(index) * day, in: context
                )
                firstTwo.append(event)
            }
            return state.snapshot
        }

        /// One review as a device would record it, without touching this store's state.
        func event(_ rating: ReviewRating, at date: Date, from previous: ReviewStateSnapshot) throws -> (event: ReviewEvent, state: ReviewStateSnapshot) {
            let result = try scheduler.scheduleReview(
                input: ReviewSchedulingInput(deckID: deck.id, cardID: card.id, currentState: previous, reviewedAt: date),
                rating: rating
            )
            return (ReviewEvent(draft: result.eventDraft), result.nextState)
        }

        /// The state after `events`, worked out by rating them one after another in time order.
        func chain(of events: [ReviewEvent]) throws -> ReviewStateSnapshot {
            var snapshot = ReviewStateSnapshot()
            for event in events.sorted(by: { $0.reviewedAt < $1.reviewedAt }) {
                snapshot = try scheduler.scheduleReview(
                    input: ReviewSchedulingInput(deckID: deck.id, cardID: card.id, currentState: snapshot, reviewedAt: event.reviewedAt),
                    rating: event.rating
                ).nextState
            }
            return snapshot
        }

        func states() throws -> [ReviewState] {
            try context.fetch(FetchDescriptor<ReviewState>()).filter { $0.cardID == card.id && $0.deletedAt == nil }
        }

        func addAudio(bytes: Int, createdAt: Date = Date()) throws -> CardAsset {
            let asset = CardAsset(
                deckID: deck.id, cardID: card.id, kind: .audio, data: Data(count: bytes), createdAt: createdAt
            )
            context.insert(asset)
            try context.save()
            return asset
        }
    }
}
