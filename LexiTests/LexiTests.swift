//
//  LexiTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Testing
import Foundation
import SwiftData
@testable import Lexi_Languages

@MainActor
struct LexiTests {

    @Test func bootstrapCreatesDefaultDeckAndActiveSelection() throws {
        let context = try makeContext()

        try LexiDataService.ensureDefaultData(in: context)

        let decks = try context.fetch(FetchDescriptor<Deck>())
        let settings = try context.fetch(FetchDescriptor<AppSettings>()).first

        #expect(decks.count == 1)
        #expect(decks.first?.name == AppStrings.localized("decks.defaultName"))
        #expect(settings?.activeDeckID == decks.first?.id)
    }

    @Test func creatingDeckPersistsAndSelectsIt() throws {
        let context = try makeContext()

        let deck = try LexiDataService.createDeck(name: " Spanish ", emoji: "🇪🇸", in: context)
        let decks = try context.fetch(FetchDescriptor<Deck>())
        let settings = try context.fetch(FetchDescriptor<AppSettings>()).first

        #expect(decks.contains { $0.id == deck.id })
        #expect(deck.name == "Spanish")
        #expect(deck.emoji == "🇪🇸")
        #expect(settings?.activeDeckID == deck.id)
    }

    @Test func renamingDeckUpdatesMetadata() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let previousUpdatedAt = deck.updatedAt

        try LexiDataService.renameDeck(deck, name: "Japanese", emoji: "🇯🇵", in: context)

        #expect(deck.name == "Japanese")
        #expect(deck.emoji == "🇯🇵")
        #expect(deck.updatedAt >= previousUpdatedAt)
    }

    @Test func switchingActiveDeckUpdatesSettings() throws {
        let context = try makeContext()
        let spanish = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let japanese = try LexiDataService.createDeck(name: "Japanese", emoji: "🇯🇵", in: context)

        try LexiDataService.setActiveDeck(spanish, in: context)

        let settings = try context.fetch(FetchDescriptor<AppSettings>()).first
        #expect(settings?.activeDeckID == spanish.id)
        #expect(settings?.activeDeckID != japanese.id)
    }

    @Test func settingAutoPlaysAudioPersistsAndDefaultsOff() throws {
        let context = try makeContext()
        try LexiDataService.ensureDefaultData(in: context)

        let before = try context.fetch(FetchDescriptor<AppSettings>()).first
        #expect(before?.autoPlaysAudio == false)

        try LexiDataService.setAutoPlaysAudio(true, in: context)

        let after = try context.fetch(FetchDescriptor<AppSettings>()).first
        #expect(after?.autoPlaysAudio == true)
    }

    @Test func creatingCardStoresTextsRelationshipAndReviewState() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)

        let card = try LexiDataService.createCard(front: " hola ", back: " hello ", deck: deck, in: context)
        let cards = try context.fetch(FetchDescriptor<Card>())
        let reviewStates = try context.fetch(FetchDescriptor<ReviewState>())

        #expect(cards.count == 1)
        #expect(card.frontText == "hola")
        #expect(card.backText == "hello")
        #expect(card.deck?.id == deck.id)
        #expect(card.deckID == deck.id)
        #expect(reviewStates.count == 1)
        #expect(reviewStates.first?.deckID == deck.id)
        #expect(reviewStates.first?.cardID == card.id)
        #expect(reviewStates.first?.phase == .new)
    }

    @Test func updatingCardTrimsFieldsAndKeepsSlotValuesInSync() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let card = try LexiDataService.createCard(front: "hola", back: "hi", deck: deck, in: context)

        try LexiDataService.updateCard(card, front: " adiós ", back: "  ", note: " ¡Adiós, amigo! ", in: context)

        #expect(card.frontText == "adiós")
        #expect(card.backText == nil)
        #expect(card.note == "¡Adiós, amigo!")
        #expect(card.slotValues == [LabelSlotValue(slotID: "target", value: "adiós")])
        #expect(throws: LexiDataError.emptyCardFront) {
            try LexiDataService.updateCard(card, front: "   ", back: nil, note: "", in: context)
        }
        #expect(card.frontText == "adiós")
    }

    @Test func softDeletedDecksAndCardsAreExcluded() throws {
        let context = try makeContext()
        let firstDeck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let secondDeck = try LexiDataService.createDeck(name: "Japanese", emoji: "🇯🇵", in: context)
        let card = try LexiDataService.createCard(front: "hola", back: nil, deck: secondDeck, in: context)

        secondDeck.deletedAt = Date()
        card.deletedAt = Date()
        try context.save()

        let decks = try context.fetch(FetchDescriptor<Deck>())
        let cards = try context.fetch(FetchDescriptor<Card>())

        #expect(LexiDataService.activeDeck(from: decks, settings: try context.fetch(FetchDescriptor<AppSettings>()))?.id == firstDeck.id)
        #expect(LexiDataService.activeCards(in: cards, for: secondDeck).isEmpty)
    }

    @Test func fsrsSchedulerSchedulesNewCardAndProducesEventDraft() throws {
        let scheduler = FSRSSchedulerService()
        let deckID = UUID()
        let cardID = UUID()
        let reviewedAt = Date(timeIntervalSince1970: 1_800_000_000)

        let result = try scheduler.scheduleReview(
            input: ReviewSchedulingInput(
                deckID: deckID,
                cardID: cardID,
                currentState: ReviewStateSnapshot(phase: .new),
                reviewedAt: reviewedAt
            ),
            rating: .good
        )

        #expect(result.nextState.phase == .learning)
        #expect(result.nextState.dueAt ?? reviewedAt > reviewedAt)
        #expect(result.nextState.stability != nil)
        #expect(result.nextState.difficulty != nil)
        #expect(result.nextState.reps == 1)
        #expect(result.eventDraft.deckID == deckID)
        #expect(result.eventDraft.cardID == cardID)
        #expect(result.eventDraft.rating == .good)
        #expect(result.eventDraft.elapsedDays == 0)
        #expect(result.eventDraft.resultingState == result.nextState)
    }

    @Test func schedulerPreviewsMatchScheduledDueDatesAcrossReviewPhases() throws {
        let scheduler = FSRSSchedulerService()
        let reviewedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let states: [ReviewStateSnapshot] = [
            ReviewStateSnapshot(phase: .new),
            ReviewStateSnapshot(
                phase: .learning,
                dueAt: reviewedAt,
                stability: 1.5,
                difficulty: 5,
                reps: 1,
                lastReviewedAt: reviewedAt
            ),
            ReviewStateSnapshot(
                phase: .relearning,
                dueAt: reviewedAt,
                stability: 2,
                difficulty: 5,
                reps: 2,
                lapses: 1,
                lastReviewedAt: reviewedAt
            ),
            ReviewStateSnapshot(
                phase: .review,
                dueAt: reviewedAt,
                stability: 5,
                difficulty: 5,
                elapsedDays: 3,
                scheduledDays: 3,
                reps: 3,
                lastReviewedAt: reviewedAt.addingTimeInterval(-3 * 86_400)
            )
        ]

        for state in states {
            let input = ReviewSchedulingInput(
                deckID: UUID(),
                cardID: UUID(),
                currentState: state,
                reviewedAt: reviewedAt
            )

            for rating in ReviewRating.allCases {
                let preview = try scheduler.previewDueDate(input: input, rating: rating)
                let scheduled = try scheduler.scheduleReview(input: input, rating: rating)
                #expect(preview == scheduled.nextState.dueAt)
            }
        }
    }

    @Test func intervalFormatterUsesLargestCompactUnit() {
        let reviewedAt = Date(timeIntervalSince1970: 1_800_000_000)

        let minute = ReviewIntervalFormatter.string(
            from: reviewedAt,
            to: reviewedAt.addingTimeInterval(10 * 60)
        )
        let day = ReviewIntervalFormatter.string(
            from: reviewedAt,
            to: reviewedAt.addingTimeInterval(3 * 86_400)
        )
        let month = ReviewIntervalFormatter.string(
            from: reviewedAt,
            to: reviewedAt.addingTimeInterval(90 * 86_400)
        )

        #expect(minute?.contains("10") == true)
        #expect(day?.contains("3") == true)
        #expect(month?.contains("3") == true)
        #expect(ReviewIntervalFormatter.string(from: reviewedAt, to: reviewedAt) == nil)
    }

    @Test func recordingReviewCreatesEventAndUpdatesReviewState() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let card = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
        let state = try reviewState(for: card, in: context)
        let reviewedAt = Date(timeIntervalSince1970: 1_800_000_000)

        let event = try ReviewSessionService.recordReview(
            card: card,
            reviewState: state,
            rating: .good,
            reviewedAt: reviewedAt,
            in: context
        )
        let events = try context.fetch(FetchDescriptor<ReviewEvent>())

        #expect(events.count == 1)
        #expect(events.first?.id == event.id)
        #expect(event.deckID == deck.id)
        #expect(event.cardID == card.id)
        #expect(event.rating == .good)
        #expect(event.elapsedDays == 0)
        #expect(event.previousState?.phase == .new)
        #expect(event.resultingState?.phase == .learning)
        #expect(state.phase == .learning)
        #expect(state.lastReviewedAt == reviewedAt)
        #expect(state.reps == 1)
    }

    @Test func queueOrdersDueCardsBeforeNewCards() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let newCard = try LexiDataService.createCard(front: "nuevo", back: "new", deck: deck, in: context)
        let dueCard = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
        let dueState = try reviewState(for: dueCard, in: context)
        configureReviewState(dueState, phase: .review, dueAt: now.addingTimeInterval(-60), reviewedAt: now.addingTimeInterval(-86_400))
        try context.save()

        let cards = try context.fetch(FetchDescriptor<Card>())
        let states = try context.fetch(FetchDescriptor<ReviewState>())
        let queue = PracticeQueueService.queue(cards: cards, reviewStates: states, deck: deck, now: now)

        #expect(queue.map(\.cardID) == [dueCard.id, newCard.id])
        #expect(queue.first?.kind == .due)
        #expect(queue.last?.kind == .new)
    }

    @Test func dueFilteringSeparatesNowAndLaterToday() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let now = Date(timeIntervalSince1970: 1_800_000_000)

        let dueNowCard = try LexiDataService.createCard(front: "uno", back: nil, deck: deck, in: context)
        let laterTodayCard = try LexiDataService.createCard(front: "dos", back: nil, deck: deck, in: context)
        let futureCard = try LexiDataService.createCard(front: "tres", back: nil, deck: deck, in: context)
        let newCard = try LexiDataService.createCard(front: "cuatro", back: nil, deck: deck, in: context)
        let buriedReviewCard = try LexiDataService.createCard(front: "cinco", back: nil, deck: deck, in: context)
        let buriedNewCard = try LexiDataService.createCard(front: "seis", back: nil, deck: deck, in: context)
        let suspendedCard = try LexiDataService.createCard(front: "siete", back: nil, deck: deck, in: context)
        let indefinitelyBuriedCard = try LexiDataService.createCard(front: "ocho", back: nil, deck: deck, in: context)

        configureReviewState(
            try reviewState(for: dueNowCard, in: context),
            phase: .review,
            dueAt: now.addingTimeInterval(-60),
            reviewedAt: now.addingTimeInterval(-86_400)
        )
        configureReviewState(
            try reviewState(for: laterTodayCard, in: context),
            phase: .review,
            dueAt: now.addingTimeInterval(3_600),
            reviewedAt: now.addingTimeInterval(-86_400)
        )
        configureReviewState(
            try reviewState(for: futureCard, in: context),
            phase: .review,
            dueAt: now.addingTimeInterval(172_800),
            reviewedAt: now.addingTimeInterval(-86_400)
        )
        let buriedReviewState = try reviewState(for: buriedReviewCard, in: context)
        configureReviewState(
            buriedReviewState,
            phase: .review,
            dueAt: now.addingTimeInterval(-60),
            reviewedAt: now.addingTimeInterval(-86_400)
        )
        buriedReviewState.isBuried = true
        buriedReviewState.buriedUntil = now.addingTimeInterval(3_600)

        let buriedNewState = try reviewState(for: buriedNewCard, in: context)
        buriedNewState.isBuried = true
        buriedNewState.buriedUntil = now.addingTimeInterval(3_600)

        let suspendedState = try reviewState(for: suspendedCard, in: context)
        configureReviewState(
            suspendedState,
            phase: .review,
            dueAt: now.addingTimeInterval(3_600),
            reviewedAt: now.addingTimeInterval(-86_400)
        )
        suspendedState.isSuspended = true

        let indefinitelyBuriedState = try reviewState(for: indefinitelyBuriedCard, in: context)
        configureReviewState(
            indefinitelyBuriedState,
            phase: .review,
            dueAt: now.addingTimeInterval(-60),
            reviewedAt: now.addingTimeInterval(-86_400)
        )
        indefinitelyBuriedState.isBuried = true
        try context.save()

        let cards = try context.fetch(FetchDescriptor<Card>())
        let states = try context.fetch(FetchDescriptor<ReviewState>())
        let queue = PracticeQueueService.queue(cards: cards, reviewStates: states, deck: deck, now: now)
        let counts = PracticeQueueService.counts(cards: cards, reviewStates: states, deck: deck, now: now)

        #expect(queue.map(\.cardID).contains(dueNowCard.id))
        #expect(!queue.map(\.cardID).contains(laterTodayCard.id))
        #expect(!queue.map(\.cardID).contains(futureCard.id))
        #expect(queue.map(\.cardID).contains(newCard.id))
        #expect(!queue.map(\.cardID).contains(buriedReviewCard.id))
        #expect(!queue.map(\.cardID).contains(buriedNewCard.id))
        #expect(counts.dueNow == queue.count)
        #expect(counts.dueNow == 2)
        #expect(counts.dueLaterToday == 3)
    }

    @Test func stateSelectionPrefersTheOldestAndIgnoresDeletedOrOtherDecks() {
        let deckID = UUID()
        let cardID = UUID()
        let base = Date()

        // However recently they were updated, the oldest-created state counts,
        // as it is the one SyncReconciler keeps; the id breaks a tie.
        let newer = ReviewState(deckID: deckID, cardID: cardID, createdAt: base.addingTimeInterval(10), updatedAt: base.addingTimeInterval(99))
        let oldest = ReviewState(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            deckID: deckID, cardID: cardID, createdAt: base, updatedAt: base
        )
        let tiedWithOldest = ReviewState(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
            deckID: deckID, cardID: cardID, createdAt: base, updatedAt: base
        )
        let olderButDeleted = ReviewState(
            deckID: deckID, cardID: cardID,
            createdAt: base.addingTimeInterval(-99), updatedAt: base, deletedAt: base
        )
        let olderInOtherDeck = ReviewState(deckID: UUID(), cardID: cardID, createdAt: base.addingTimeInterval(-99))

        let canonical = PracticeQueueService.canonicalStatesByCardID(
            [newer, tiedWithOldest, oldest, olderButDeleted, olderInOtherDeck],
            deckID: deckID
        )

        #expect(canonical.count == 1)
        #expect(canonical[cardID] === oldest)
    }

    private func makeContext() throws -> ModelContext {
        let container = try LexiModelContainer.make(isStoredInMemoryOnly: true)
        return ModelContext(container)
    }

    private func reviewState(for card: Card, in context: ModelContext) throws -> ReviewState {
        let states = try context.fetch(FetchDescriptor<ReviewState>())
        return try #require(states.first { $0.cardID == card.id })
    }

    private func configureReviewState(
        _ state: ReviewState,
        phase: ReviewPhase,
        dueAt: Date,
        reviewedAt: Date
    ) {
        state.phase = phase
        state.dueAt = dueAt
        state.stability = 2.0
        state.difficulty = 5.0
        state.elapsedDays = 1
        state.scheduledDays = 1
        state.reps = 1
        state.lastReviewedAt = reviewedAt
    }

}
