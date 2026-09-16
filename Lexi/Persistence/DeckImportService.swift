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
    static func importDeck(
        from exportedDeck: ExportedDeck,
        name: String,
        emoji: String,
        includeProgress: Bool,
        in context: ModelContext
    ) throws -> Deck {
        let deck = Deck(
            name: LexiDataService.sanitizedName(name, fallback: AppStrings.localized("decks.defaultName")),
            emoji: LexiDataService.sanitizedEmoji(emoji),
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

            // `ReviewState` is a derived projection (§20) — rather than trust a
            // standalone snapshot, replay the real review events (in order) and
            // let the last one's resulting state become current, same as the
            // app does locally. This is what makes an import with progress
            // included a true continuation rather than a lossy copy.
            var latestResultingState: ReviewStateSnapshot?
            if includeProgress {
                for exportedEvent in exportedCard.reviewEvents.sorted(by: { $0.reviewedAt < $1.reviewedAt }) {
                    let event = ReviewEvent(
                        deckID: deck.id,
                        cardID: card.id,
                        rating: exportedEvent.rating,
                        schedulerKind: exportedEvent.schedulerKind,
                        schedulerVersion: exportedEvent.schedulerVersion,
                        reviewedAt: exportedEvent.reviewedAt,
                        elapsedDays: exportedEvent.elapsedDays,
                        previousState: exportedEvent.previousState,
                        resultingState: exportedEvent.resultingState,
                        durationSeconds: exportedEvent.durationSeconds
                    )
                    context.insert(event)
                    latestResultingState = exportedEvent.resultingState ?? latestResultingState
                }
            }

            let reviewState = ReviewState(deckID: deck.id, cardID: card.id, phase: .new)
            if let latestResultingState {
                reviewState.apply(latestResultingState, updatedAt: latestResultingState.lastReviewedAt ?? Date())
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
