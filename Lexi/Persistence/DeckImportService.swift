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
        try DeckArchive.readManifest(LexiDeckExportDocument.self, from: data)
    }

    static func validate(_ document: LexiDeckExportDocument) throws {
        guard (lexiOldestSupportedExportSpecVersion...lexiExportSpecVersion).contains(document.specVersion) else {
            throw DeckImportError.unsupportedSpecVersion(found: document.specVersion)
        }
        guard !document.decks.isEmpty else {
            throw DeckImportError.noDecksInFile
        }
        // The card spec moves separately from the deck spec: a supported deck can still hold cards
        // written for a card spec this build doesn't know, which would import with data silently missing.
        for card in document.decks.flatMap(\.cards)
        where !(lexiOldestSupportedCardSpecVersion...lexiCardSpecVersion).contains(card.specVersion) {
            throw DeckImportError.unsupportedSpecVersion(found: card.specVersion)
        }
    }

    static func decodeCards(_ data: Data) throws -> LexiCardsDocument {
        try DeckArchive.readManifest(LexiCardsDocument.self, from: data)
    }

    static func validateCards(_ document: LexiCardsDocument) throws {
        guard (lexiOldestSupportedCardSpecVersion...lexiCardSpecVersion).contains(document.cardSpecVersion) else {
            throw DeckImportError.unsupportedSpecVersion(found: document.cardSpecVersion)
        }
        guard !document.cards.isEmpty else {
            throw DeckImportError.noCardsInFile
        }
    }

    /// Adds `entries` to `deck` as brand-new cards. This only ever inserts: no existing card, review
    /// history, scheduling state, asset or deck setting is read for matching, changed or removed, and
    /// the active deck stays as it was. An entry with a blank front is skipped.
    @discardableResult
    static func importCards(_ entries: [NewCardEntry], into deck: Deck, in context: ModelContext) throws -> Int {
        var added = 0
        for entry in entries where !entry.frontText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try LexiDataService.createCard(front: entry.frontText, back: entry.backText, note: entry.note ?? "", deck: deck, in: context)
            added += 1
        }
        return added
    }

    @discardableResult
    static func importDeck(
        from exportedDeck: ExportedDeck,
        name: String,
        emoji: String,
        includeProgress: Bool,
        includeAudio: Bool = false,
        archiveData: Data? = nil,
        in context: ModelContext
    ) throws -> Deck {
        // A language this build has no voice for would leave generating audio
        // stuck on a deck setting nobody can change to it, and a voice that
        // doesn't speak the deck's language falls back to the default one.
        let voiceLanguage = exportedDeck.voiceLanguage.flatMap { VoicePack.languages.contains($0) ? $0 : nil }
        let voice = voiceLanguage.flatMap { language in
            exportedDeck.voice.flatMap { id in
                VoicePack.voices(forLanguage: language).contains { $0.id == id } ? id : nil
            }
        }
        let deck = Deck(
            name: LexiDataService.sanitizedName(name, fallback: AppStrings.localized("decks.defaultName")),
            emoji: LexiDataService.sanitizedEmoji(emoji),
            labelSlots: exportedDeck.labelSlots,
            voiceLanguageCode: voiceLanguage,
            voiceID: voice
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

            if includeAudio, let archiveData,
               let exportedAsset = exportedCard.assets.first(where: { $0.kind == .audio }) {
                importAudioAsset(exportedAsset, cardID: card.id, deckID: deck.id, archiveData: archiveData, in: context)
            }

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

        LexiDataService.activate(deck, in: try LexiDataService.settings(in: context))

        try context.save()
        return deck
    }

    /// Imports one card's audio, if the archive actually has it. Never
    /// fatal — a missing, oversized, unsafe-pathed, or empty entry just
    /// means the card comes in without its recording rather than failing
    /// the whole import.
    private static func importAudioAsset(
        _ exportedAsset: ExportedCardAsset,
        cardID: UUID,
        deckID: UUID,
        archiveData: Data,
        in context: ModelContext
    ) {
        guard isSafeAssetPath(exportedAsset.fileName),
              let data = DeckArchive.readAssetData(named: exportedAsset.fileName, from: archiveData),
              !data.isEmpty else {
            return
        }

        let asset = CardAsset(
            // Always a fresh id — the exported one belonged to the source
            // device's CardAsset row, not this new one (§21, §27).
            deckID: deckID,
            cardID: cardID,
            kind: .audio,
            data: data,
            mimeType: exportedAsset.mimeType ?? StagedAudioClip.mimeType,
            durationSeconds: exportedAsset.durationSeconds,
            isGenerated: exportedAsset.isGenerated ?? false
        )
        context.insert(asset)
    }

    /// Independent of the validator script (`scripts/validate-lexideck.sh`)
    /// checking the same thing — this app-side check is what actually keeps
    /// a hand-crafted `fileName` from resolving somewhere unintended, since
    /// the validator is only advisory tooling, not something malicious
    /// input is guaranteed to have passed through.
    private static func isSafeAssetPath(_ path: String) -> Bool {
        guard path.hasPrefix("assets/"), !path.hasPrefix("/") else { return false }
        return !path.split(separator: "/").contains("..")
    }
}
