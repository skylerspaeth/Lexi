//
//  DeckExportService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/11/26.
//

import Foundation
import SwiftData

enum DeckExportService {
    static func buildDocument(for deck: Deck, includeProgress: Bool, in context: ModelContext) throws -> LexiDeckExportDocument {
        let allCards = try context.fetch(FetchDescriptor<Card>())
        let deckCards = allCards.filter { card in
            card.deletedAt == nil && (card.deck?.id == deck.id || card.deckID == deck.id)
        }

        let reviewStates: [UUID: ReviewState]
        if includeProgress {
            let allStates = try context.fetch(FetchDescriptor<ReviewState>())
            reviewStates = Dictionary(
                allStates.filter { $0.deletedAt == nil }.map { ($0.cardID, $0) },
                uniquingKeysWith: { first, _ in first }
            )
        } else {
            reviewStates = [:]
        }

        let exportedCards = deckCards.map { card in
            ExportedCard(
                id: card.id,
                frontText: card.frontText,
                backText: card.backText,
                slotValues: card.slotValues,
                note: card.note,
                createdAt: card.createdAt,
                updatedAt: card.updatedAt,
                review: reviewStates[card.id]?.snapshot
            )
        }

        let exportedDeck = ExportedDeck(
            id: deck.id,
            name: deck.name,
            emoji: deck.emoji,
            labelSlots: deck.labelSlots,
            createdAt: deck.createdAt,
            updatedAt: deck.updatedAt,
            cards: exportedCards
        )

        return LexiDeckExportDocument(includesProgress: includeProgress, decks: [exportedDeck])
    }

    /// A base filename (no extension — `.fileExporter` appends one from the document's `UTType`).
    static func suggestedFileName(for deck: Deck) -> String {
        let sanitized = deck.name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: CharacterSet(charactersIn: "/\\:"))
            .joined(separator: "-")

        let fallback = AppStrings.localized("decks.defaultName")
        return sanitized.isEmpty ? fallback : sanitized
    }
}
