//
//  LexiDataService.swift
//  Lexi
//
//  Created by Codex on 5/27/26.
//

import Foundation
import SwiftData

enum LexiDataService {
    static func ensureDefaultData(in context: ModelContext) throws {
        let settings = try settings(in: context)
        let decks = try activeDecks(in: context)

        if decks.isEmpty {
            let deck = Deck(name: AppStrings.localized("decks.defaultName"), emoji: "🌎")
            context.insert(deck)
            settings.activeDeckID = deck.id
            settings.updatedAt = Date()
        } else if activeDeck(from: decks, settings: [settings]) == nil {
            settings.activeDeckID = decks.first?.id
            settings.updatedAt = Date()
        }

        try context.save()
    }

    @discardableResult
    static func createDeck(name: String, emoji: String, in context: ModelContext) throws -> Deck {
        let deck = Deck(
            name: sanitizedName(name, fallback: AppStrings.localized("decks.defaultName")),
            emoji: sanitizedEmoji(emoji)
        )
        context.insert(deck)

        let settings = try settings(in: context)
        settings.activeDeckID = deck.id
        settings.updatedAt = Date()

        try context.save()
        return deck
    }

    static func renameDeck(_ deck: Deck, name: String, emoji: String, in context: ModelContext) throws {
        deck.name = sanitizedName(name, fallback: deck.name)
        deck.emoji = sanitizedEmoji(emoji)
        deck.updatedAt = Date()
        try context.save()
    }

    static func setActiveDeck(_ deck: Deck, in context: ModelContext) throws {
        guard deck.deletedAt == nil else { return }

        let settings = try settings(in: context)
        settings.activeDeckID = deck.id
        settings.updatedAt = Date()
        try context.save()
    }

    @discardableResult
    static func createCard(front: String, back: String?, deck: Deck, in context: ModelContext) throws -> Card {
        let frontText = front.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !frontText.isEmpty else {
            throw LexiDataError.emptyCardFront
        }

        let backText = back?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedBackText = backText?.isEmpty == true ? nil : backText
        let card = Card(
            deck: deck,
            deckID: deck.id,
            frontText: frontText,
            backText: normalizedBackText,
            slotValues: slotValues(front: frontText, back: normalizedBackText)
        )
        context.insert(card)

        let reviewState = ReviewState(deckID: deck.id, cardID: card.id, phase: .new)
        context.insert(reviewState)

        deck.updatedAt = Date()
        try context.save()
        return card
    }

    static func activeDeck(from decks: [Deck], settings: [AppSettings]) -> Deck? {
        let availableDecks = decks
            .filter { $0.deletedAt == nil }
            .sorted { $0.createdAt < $1.createdAt }
        guard !availableDecks.isEmpty else { return nil }

        let activeDeckID = settings.sorted { $0.createdAt < $1.createdAt }.first?.activeDeckID
        return availableDecks.first { $0.id == activeDeckID } ?? availableDecks.first
    }

    static func activeCards(in cards: [Card], for deck: Deck?) -> [Card] {
        guard let deck else { return [] }

        return cards.filter { card in
            card.deletedAt == nil && (card.deck?.id == deck.id || card.deckID == deck.id)
        }
    }

    static func settings(in context: ModelContext) throws -> AppSettings {
        if let existing = try context.fetch(FetchDescriptor<AppSettings>()).first {
            return existing
        }

        let settings = AppSettings()
        context.insert(settings)
        return settings
    }

    private static func activeDecks(in context: ModelContext) throws -> [Deck] {
        try context.fetch(FetchDescriptor<Deck>()).filter { $0.deletedAt == nil }
    }

    private static func sanitizedName(_ name: String, fallback: String) -> String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? fallback : trimmedName
    }

    private static func sanitizedEmoji(_ emoji: String) -> String {
        let trimmedEmoji = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedEmoji.isEmpty ? "🌎" : String(trimmedEmoji.prefix(1))
    }

    private static func slotValues(front: String, back: String?) -> [LabelSlotValue] {
        var values = [LabelSlotValue(slotID: "target", value: front)]

        if let back {
            values.append(LabelSlotValue(slotID: "meaning", value: back))
        }

        return values
    }
}

enum LexiDataError: Error, Equatable {
    case emptyCardFront
}
