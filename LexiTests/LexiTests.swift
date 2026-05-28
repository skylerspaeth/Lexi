//
//  LexiTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Testing
import Foundation
import SwiftData
@testable import Lexi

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

    private func makeContext() throws -> ModelContext {
        let container = try LexiModelContainer.make(isStoredInMemoryOnly: true)
        return ModelContext(container)
    }

}
