//
//  DeckExportService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/11/26.
//

import Foundation
import SwiftData

/// A built manifest plus the raw bytes of every asset it references, keyed
/// by the archive path named in the corresponding `ExportedCardAsset
/// .fileName`. Kept separate from the manifest itself so a card's audio
/// never has to be base64-inlined into the JSON — `DeckArchive` writes
/// `assetFiles` as their own zip entries alongside `manifest.json`.
struct DeckExportBundle: Sendable {
    var document: LexiDeckExportDocument
    var assetFiles: [String: Data]
}

enum DeckExportService {
    static func buildDocument(
        for deck: Deck,
        includeProgress: Bool,
        includeAudio: Bool,
        in context: ModelContext
    ) throws -> DeckExportBundle {
        let allCards = try context.fetch(FetchDescriptor<Card>())
        let deckCards = allCards.filter { card in
            card.deletedAt == nil && (card.deck?.id == deck.id || card.deckID == deck.id)
        }

        let eventsByCardID: [UUID: [ReviewEvent]]
        if includeProgress {
            let allEvents = try context.fetch(FetchDescriptor<ReviewEvent>())
            eventsByCardID = Dictionary(grouping: allEvents.filter { $0.deckID == deck.id }, by: \.cardID)
        } else {
            eventsByCardID = [:]
        }

        var assetFiles: [String: Data] = [:]

        let exportedCards = deckCards.map { card -> ExportedCard in
            let events = (eventsByCardID[card.id] ?? []).sorted { $0.reviewedAt < $1.reviewedAt }

            var exportedAssets: [ExportedCardAsset] = []
            if includeAudio,
               let asset = try? CardMediaService.activeAudio(for: card.id, in: context),
               let data = asset.data {
                let fileName = "assets/\(asset.id).m4a"
                exportedAssets.append(ExportedCardAsset(
                    id: asset.id,
                    kind: .audio,
                    fileName: fileName,
                    mimeType: asset.mimeType,
                    durationSeconds: asset.durationSeconds,
                    isGenerated: asset.isGenerated
                ))
                assetFiles[fileName] = data
            }

            return ExportedCard(
                id: card.id,
                frontText: card.frontText,
                backText: card.backText,
                slotValues: card.slotValues,
                note: card.note,
                createdAt: card.createdAt,
                updatedAt: card.updatedAt,
                assets: exportedAssets,
                reviewEvents: events.map { event in
                    ExportedReviewEvent(
                        id: event.id,
                        rating: event.rating,
                        schedulerKind: event.schedulerKind,
                        schedulerVersion: event.schedulerVersion,
                        reviewedAt: event.reviewedAt,
                        elapsedDays: event.elapsedDays,
                        durationSeconds: event.durationSeconds,
                        previousState: event.previousState,
                        resultingState: event.resultingState
                    )
                }
            )
        }

        let exportedDeck = ExportedDeck(
            id: deck.id,
            name: deck.name,
            emoji: deck.emoji,
            labelSlots: deck.labelSlots,
            createdAt: deck.createdAt,
            updatedAt: deck.updatedAt,
            cards: exportedCards,
            voiceLanguage: deck.voiceLanguageCode,
            voice: deck.voiceID,
            voiceSpeed: deck.voiceSpeed
        )

        let document = LexiDeckExportDocument(includesProgress: includeProgress, decks: [exportedDeck])
        return DeckExportBundle(document: document, assetFiles: assetFiles)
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
