//
//  DeckImportService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/11/26.
//

import Foundation
import SwiftData

/// Bounds on an imported file, which may come from anyone. Each is far beyond
/// what a real deck holds. Mirrored in `scripts/lexideck-validator/common.jq`.
nonisolated enum DeckImportLimits {
    static let maxManifestBytes: UInt64 = 256 * 1_024 * 1_024
    /// One clip. A 30 second recording is well under 1 MB.
    static let maxAssetBytes: UInt64 = 8 * 1_024 * 1_024
    /// All the clips one import would store.
    static let maxTotalAssetBytes: UInt64 = 1_024 * 1_024 * 1_024
    static let maxCards = 100_000
    static let maxTextLength = 100_000
    /// Review history and durations, which the app does arithmetic with: a
    /// number far out of range would crash it, on every launch once stored.
    static let numberRange = 0...1_000_000_000.0
}

enum DeckImportService {
    static func decode(_ data: Data) throws -> LexiDeckExportDocument {
        try DeckArchive.readManifest(LexiDeckExportDocument.self, from: data)
    }

    /// Pass the file's `archiveData` to also check how much its clips unpack to.
    static func validate(_ document: LexiDeckExportDocument, archiveData: Data? = nil) throws {
        guard (lexiOldestSupportedExportSpecVersion...lexiExportSpecVersion).contains(document.specVersion) else {
            throw DeckImportError.unsupportedSpecVersion(found: document.specVersion)
        }
        guard !document.decks.isEmpty else {
            throw DeckImportError.noDecksInFile
        }
        // The card spec moves separately from the deck spec: a supported deck can still hold cards
        // written for a card spec this build doesn't know, which would import with data silently missing.
        let cards = document.decks.flatMap(\.cards)
        for card in cards
        where !(lexiOldestSupportedCardSpecVersion...lexiCardSpecVersion).contains(card.specVersion) {
            throw DeckImportError.unsupportedSpecVersion(found: card.specVersion)
        }

        var texts = document.decks.flatMap { [$0.name, $0.emoji] }
        texts += document.decks.flatMap(\.labelSlots).flatMap { [$0.id, $0.titleKey, $0.promptKey] }
        texts += cards.flatMap { [$0.frontText, $0.backText ?? "", $0.note] }
        texts += cards.flatMap(\.slotValues).flatMap { [$0.slotID, $0.value] }
        try checkSize(cardCount: cards.count, texts: texts)

        guard cards.flatMap(numbers).allSatisfy(DeckImportLimits.numberRange.contains) else {
            throw DeckImportError.malformedFile
        }

        if let archiveData {
            let sizes = DeckArchive.entrySizes(in: archiveData)
            // Only what `importDeck` would store: each card's first clip, if
            // it is small enough to be read at all.
            let clipBytes = cards.compactMap { card in card.assets.first { $0.kind == .audio } }
                .compactMap { sizes[$0.fileName] }
                .filter { $0 <= DeckImportLimits.maxAssetBytes }
                .reduce(0, +)
            guard clipBytes <= DeckImportLimits.maxTotalAssetBytes else { throw DeckImportError.tooLarge }
        }
    }

    private static func checkSize(cardCount: Int, texts: [String]) throws {
        guard cardCount <= DeckImportLimits.maxCards,
              texts.allSatisfy({ $0.count <= DeckImportLimits.maxTextLength }) else {
            throw DeckImportError.tooLarge
        }
    }

    private nonisolated static func numbers(in card: ExportedCard) -> [Double] {
        var numbers = card.assets.compactMap(\.durationSeconds)
        for event in card.reviewEvents {
            numbers += [Double(event.elapsedDays), event.durationSeconds]
            for state in [event.previousState, event.resultingState].compactMap({ $0 }) {
                let counts = [state.learningStepIndex, state.elapsedDays, state.scheduledDays, state.reps, state.lapses]
                numbers += counts.map(Double.init) + [state.stability ?? 0, state.difficulty ?? 0]
            }
        }
        return numbers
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
        try checkSize(
            cardCount: document.cards.count,
            texts: document.cards.flatMap { [$0.frontText, $0.backText ?? "", $0.note ?? ""] }
        )
    }

    /// How an incoming card relates to what a deck already holds.
    enum CardDuplicate {
        case none
        /// A card with the same front exists (ignoring case and Cyrillic stress marks), but its back or context differs.
        case sameFront
        /// A card with exactly the same front, back and context exists.
        case identical
        /// The front is blank, which a card can't have.
        case blank

        /// Whether the card can be added at all; the other two cases are skipped.
        var canImport: Bool { self != .identical && self != .blank }
    }

    static func duplicates(of entries: [NewCardEntry], in deck: Deck) -> [CardDuplicate] {
        let existing = LexiDataService.activeCards(in: deck.cards ?? [], for: deck)
        let exact = Set(existing.map { exactKey(front: $0.frontText, back: $0.backText, note: $0.note) })
        let fronts = Set(existing.map { frontKey($0.frontText) })
        return entries.map { entry in
            if entry.frontText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .blank }
            if exact.contains(exactKey(front: entry.frontText, back: entry.backText, note: entry.note)) { return .identical }
            return fronts.contains(frontKey(entry.frontText)) ? .sameFront : .none
        }
    }

    /// What `LexiDataService.createCard` would store, so a card compares equal to its own earlier import.
    private static func exactKey(front: String, back: String?, note: String?) -> String {
        [front, back ?? "", note ?? ""].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.joined(separator: "\u{1F}")
    }

    private static func frontKey(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).searchKey
    }

    /// Adds `entries` to `deck` as brand-new cards. This only ever inserts: no existing card, review
    /// history, scheduling state, asset or deck setting is changed or removed, and the active deck stays
    /// as it was. An entry with a blank front, or one identical to a card the deck already has (so
    /// importing the same file twice adds nothing the second time), is skipped.
    @discardableResult
    static func importCards(_ entries: [NewCardEntry], into deck: Deck, in context: ModelContext) throws -> Int {
        var added = 0
        for (entry, duplicate) in zip(entries, duplicates(of: entries, in: deck)) where duplicate.canImport {
            try LexiDataService.createCard(front: entry.frontText, back: entry.backText, note: entry.note ?? "", deck: deck, in: context)
            added += 1
        }
        return added
    }

    /// The voice an exported deck can be imported with: nil if it had none, or
    /// names a language or a voice this build doesn't have. A deck that named
    /// no particular voice takes its language's default.
    nonisolated static func supportedVoice(of exportedDeck: ExportedDeck) -> VoicePack? {
        guard let language = exportedDeck.voiceLanguage else { return nil }
        guard let id = exportedDeck.voice else { return VoicePack.defaultPack(forLanguage: language) }
        return VoicePack.voices(forLanguage: language).first { $0.id == id }
    }

    /// Imports `exportedDeck` as a new deck, saves it and makes it the active one.
    @discardableResult
    static func importDeck(
        from exportedDeck: ExportedDeck,
        name: String,
        emoji: String,
        includeProgress: Bool,
        includeAudio: Bool = false,
        includeVoice: Bool = true,
        archiveData: Data? = nil,
        newCardsPerDay: Int = Deck.defaultNewCardsPerDay,
        in context: ModelContext
    ) throws -> Deck {
        let deck = try insertDeck(
            from: exportedDeck, name: name, emoji: emoji, includeProgress: includeProgress, includeAudio: includeAudio,
            includeVoice: includeVoice, archiveData: archiveData, newCardsPerDay: newCardsPerDay, in: context
        )
        LexiDataService.activate(deck, in: try LexiDataService.settings(in: context))
        try context.save()
        return deck
    }

    /// `importDeck` off the main actor, in a context of its own, so a large deck doesn't freeze the app (6,000 cards
    /// with audio take seconds). It returns the deck's ID once it is saved, and leaves making it active to the caller.
    /// `progress` gets the share of cards done.
    @concurrent
    nonisolated static func importDeckInBackground(
        from exportedDeck: ExportedDeck,
        name: String,
        emoji: String,
        includeProgress: Bool,
        includeAudio: Bool,
        includeVoice: Bool,
        archiveData: Data,
        newCardsPerDay: Int,
        into container: ModelContainer,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> UUID {
        let context = ModelContext(container)
        context.author = SyncReconciler.localAuthor
        let deck = try insertDeck(
            from: exportedDeck, name: name, emoji: emoji, includeProgress: includeProgress, includeAudio: includeAudio,
            includeVoice: includeVoice, archiveData: archiveData, newCardsPerDay: newCardsPerDay, in: context,
            progress: progress
        )
        try context.save()
        return deck.id
    }

    private nonisolated static func insertDeck(
        from exportedDeck: ExportedDeck,
        name: String,
        emoji: String,
        includeProgress: Bool,
        includeAudio: Bool,
        includeVoice: Bool,
        archiveData: Data?,
        newCardsPerDay: Int,
        in context: ModelContext,
        progress: (Double) -> Void = { _ in }
    ) throws -> Deck {
        let voice = includeVoice ? supportedVoice(of: exportedDeck) : nil
        let deck = Deck(
            name: LexiDataService.sanitizedName(name, fallback: AppStrings.localized("decks.defaultName")),
            emoji: LexiDataService.sanitizedEmoji(emoji),
            labelSlots: exportedDeck.labelSlots,
            voiceLanguageCode: voice?.baseLanguage,
            voiceID: voice.flatMap { _ in exportedDeck.voice },
            voiceSpeed: voice == nil ? nil : exportedDeck.voiceSpeed.flatMap { Deck.voiceSpeedRange.contains($0) ? $0 : nil }
        )
        deck.newCardsPerDay = newCardsPerDay
        context.insert(deck)
        let readAsset = includeAudio ? archiveData.map(DeckArchive.assetReader) : nil

        // A hundred reports at most, not one per card.
        let reportEvery = max(1, exportedDeck.cards.count / 100)
        for (index, exportedCard) in exportedDeck.cards.enumerated() {
            if index % reportEvery == 0 { progress(Double(index) / Double(exportedDeck.cards.count)) }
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

            if let readAsset,
               let exportedAsset = exportedCard.assets.first(where: { $0.kind == .audio }) {
                importAudioAsset(exportedAsset, cardID: card.id, deckID: deck.id, readAsset: readAsset, in: context)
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
                        id: exportedEvent.id ?? UUID(),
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
        progress(1)
        return deck
    }

    /// Imports one card's audio, if the archive actually has it. Never
    /// fatal — a missing, oversized, unsafe-pathed, or empty entry just
    /// means the card comes in without its recording rather than failing
    /// the whole import.
    private nonisolated static func importAudioAsset(
        _ exportedAsset: ExportedCardAsset,
        cardID: UUID,
        deckID: UUID,
        readAsset: (String) -> Data?,
        in context: ModelContext
    ) {
        guard isSafeAssetPath(exportedAsset.fileName),
              let data = readAsset(exportedAsset.fileName),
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
    private nonisolated static func isSafeAssetPath(_ path: String) -> Bool {
        guard path.hasPrefix("assets/"), !path.hasPrefix("/") else { return false }
        return !path.split(separator: "/").contains("..")
    }
}
