//
//  DeckImportService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/11/26.
//

import Foundation
import SwiftData

enum DeckImportService {
    static func decode(_ data: Data) throws -> LexiDeckExportDocument {
        try DeckArchive.readDocument(from: data)
    }

    static func validate(_ document: LexiDeckExportDocument) throws {
        guard document.specVersion == lexiExportSpecVersion else {
            throw DeckImportError.unsupportedSpecVersion(found: document.specVersion)
        }
        guard !document.decks.isEmpty else {
            throw DeckImportError.noDecksInFile
        }
    }

    @discardableResult
    static func importDeck(from exportedDeck: ExportedDeck, includeProgress: Bool, in context: ModelContext) throws -> Deck {
        let deck = Deck(
            name: LexiDataService.sanitizedName(exportedDeck.name, fallback: AppStrings.localized("decks.defaultName")),
            emoji: LexiDataService.sanitizedEmoji(exportedDeck.emoji),
            labelSlots: exportedDeck.labelSlots
        )
        context.insert(deck)

        for exportedCard in exportedDeck.cards {
            let frontText = exportedCard.frontText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !frontText.isEmpty else { continue }

            let card = Card(
                deck: deck,
                deckID: deck.id,
                frontText: frontText,
                backText: exportedCard.backText,
                slotValues: exportedCard.slotValues,
                note: exportedCard.note,
                createdAt: exportedCard.createdAt,
                updatedAt: exportedCard.updatedAt
            )
            context.insert(card)

            let reviewState: ReviewState
            if includeProgress, let snapshot = exportedCard.review {
                reviewState = ReviewState(deckID: deck.id, cardID: card.id)
                reviewState.apply(snapshot)
            } else {
                reviewState = ReviewState(deckID: deck.id, cardID: card.id, phase: .new)
            }
            context.insert(reviewState)
        }

        let settings = try LexiDataService.settings(in: context)
        settings.activeDeckID = deck.id
        settings.updatedAt = Date()

        try context.save()
        return deck
    }
}
