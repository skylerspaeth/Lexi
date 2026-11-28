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
            activate(deck, in: settings)
        } else if activeDeck(from: decks, settings: [settings]) == nil, let fallback = decks.first {
            activate(fallback, in: settings)
        } else if let current = activeDeck(from: decks, settings: [settings]), current.lastActiveAt == nil {
            // A store from before `lastActiveAt` existed: without this, the
            // deck the user was on at upgrade time would rank by creation
            // date and could land below decks they haven't touched in ages.
            current.lastActiveAt = Date()
        }

        try context.save()
    }

    @discardableResult
    static func createDeck(
        name: String,
        emoji: String,
        voiceLanguageCode: String? = nil,
        voiceID: String? = nil,
        in context: ModelContext
    ) throws -> Deck {
        let deck = Deck(
            name: sanitizedName(name, fallback: AppStrings.localized("decks.defaultName")),
            emoji: sanitizedEmoji(emoji),
            voiceLanguageCode: voiceLanguageCode,
            voiceID: voiceLanguageCode.flatMap { language in
                VoicePack.voices(forLanguage: language).contains { $0.id == voiceID } ? voiceID : nil
            }
        )
        context.insert(deck)

        activate(deck, in: try settings(in: context))

        try context.save()
        return deck
    }

    static func renameDeck(_ deck: Deck, name: String, emoji: String, in context: ModelContext) throws {
        deck.name = sanitizedName(name, fallback: deck.name)
        deck.emoji = sanitizedEmoji(emoji)
        deck.updatedAt = Date()
        try context.save()
    }

    /// Sets the deck's voice. A nil `voiceID` means the language's default.
    static func setVoice(languageCode: String?, voiceID: String?, for deck: Deck, in context: ModelContext) throws {
        // A voice only counts if it speaks the language it is set with.
        let voiceID = languageCode.flatMap { language in
            VoicePack.voices(forLanguage: language).contains { $0.id == voiceID } ? voiceID : nil
        }
        guard deck.voiceLanguageCode != languageCode || deck.voiceID != voiceID else { return }
        deck.voiceLanguageCode = languageCode
        deck.voiceID = voiceID
        deck.updatedAt = Date()
        try context.save()
    }

    /// Sets the speed the deck's generated audio starts at. Nil, or the
    /// default, clears it.
    static func setVoiceSpeed(_ speed: Double?, for deck: Deck, in context: ModelContext) throws {
        let speed = speed.flatMap { $0 == Double(SherpaEngine.Settings().speed) ? nil : $0 }
        guard deck.voiceSpeed != speed else { return }
        deck.voiceSpeed = speed
        deck.updatedAt = Date()
        try context.save()
    }

    static func setNewCardsPerDay(_ count: Int, for deck: Deck, in context: ModelContext) throws {
        guard deck.newCardsPerDay != count else { return }
        deck.newCardsPerDay = count
        deck.updatedAt = Date()
        try context.save()
    }

    /// Lets `count` more new cards into today than it has had, whatever the
    /// deck's daily number is.
    static func allowMoreNewCards(_ count: Int, for deck: Deck, in context: ModelContext, now: Date = Date()) throws {
        let dayStart = PracticeQueueService.startOfStudyDay(now, dayStartHour: try settings(in: context).dayStartHour)
        let deckID = deck.id
        let events = try context.fetch(FetchDescriptor<ReviewEvent>(
            predicate: #Predicate { $0.deckID == deckID && $0.reviewedAt >= dayStart }
        ))
        let introduced = PracticeQueueService.history(of: events, deckID: deckID, since: dayStart).introducedCount

        deck.extraNewCards = introduced - deck.newCardsPerDay + count
        deck.extraNewCardsGrantedAt = now
        deck.updatedAt = now
        try context.save()
    }

    static func deleteDeck(_ deck: Deck, in context: ModelContext) throws {
        guard deck.deletedAt == nil else { return }

        let deletedAt = Date()
        deck.deletedAt = deletedAt
        deck.updatedAt = deletedAt

        let cards = try context.fetch(FetchDescriptor<Card>())
        let deckCards = cards.filter { card in
            card.deckID == deck.id || card.deck?.id == deck.id
        }
        for card in deckCards {
            softDelete(card, deletedAt: deletedAt)
        }

        let reviewStates = try context.fetch(FetchDescriptor<ReviewState>())
        for state in reviewStates where state.deckID == deck.id {
            softDelete(state, deletedAt: deletedAt)
        }

        for asset in try CardMediaService.liveAssets(forDeckID: deck.id, in: context) {
            CardMediaService.tombstone(asset, at: deletedAt)
        }

        let settings = try settings(in: context)
        if settings.activeDeckID == deck.id {
            let remainingDecks = decksByRecentActivity(try activeDecks(in: context), activeDeckID: nil)
            if let remainingDeck = remainingDecks.first(where: { $0.id != deck.id }) {
                activate(remainingDeck, in: settings, at: deletedAt)
            } else {
                settings.activeDeckID = nil
                settings.updatedAt = deletedAt
            }
        }

        try context.save()
    }

    static func setActiveDeck(_ deck: Deck, in context: ModelContext) throws {
        guard deck.deletedAt == nil else { return }

        activate(deck, in: try settings(in: context))
        try context.save()
    }

    /// Makes `deck` the active deck and records when, so the deck switcher can
    /// list decks by recency. Every path that changes the active deck goes
    /// through here to keep `activeDeckID` and `lastActiveAt` in step.
    static func activate(_ deck: Deck, in settings: AppSettings, at date: Date = Date()) {
        settings.activeDeckID = deck.id
        settings.updatedAt = date
        deck.lastActiveAt = date
    }

    /// Live decks ordered for the deck switcher: the active deck first, then
    /// the rest from most to least recently active. Decks that have never
    /// been active (including ones from before `lastActiveAt` existed) fall
    /// back to their creation date, so newer decks rank above older ones.
    static func decksByRecentActivity(_ decks: [Deck], activeDeckID: UUID?) -> [Deck] {
        func recency(_ deck: Deck) -> Date { deck.lastActiveAt ?? deck.createdAt }

        return decks
            .filter { $0.deletedAt == nil }
            .sorted { lhs, rhs in
                if (lhs.id == activeDeckID) != (rhs.id == activeDeckID) { return lhs.id == activeDeckID }
                if recency(lhs) != recency(rhs) { return recency(lhs) > recency(rhs) }
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
                return lhs.id.uuidString < rhs.id.uuidString
            }
    }

    static func setDebugModeEnabled(_ isEnabled: Bool, in context: ModelContext) throws {
        let settings = try settings(in: context)
        settings.isDebugModeEnabled = isEnabled
        settings.updatedAt = Date()
        try context.save()
    }

    static func setShowsFrontTextOnCardBack(_ isEnabled: Bool, in context: ModelContext) throws {
        let settings = try settings(in: context)
        settings.showsFrontTextOnCardBack = isEnabled
        settings.updatedAt = Date()
        try context.save()
    }

    static func setAutoPlaysAudio(_ isEnabled: Bool, in context: ModelContext) throws {
        let settings = try settings(in: context)
        settings.autoPlaysAudio = isEnabled
        settings.updatedAt = Date()
        try context.save()
    }

    static func setDayStartHour(_ hour: Int, in context: ModelContext) throws {
        let settings = try settings(in: context)
        settings.dayStartHour = min(max(hour, 0), 23)
        settings.updatedAt = Date()
        try context.save()
    }

    static func setPrimaryCardFontSize(_ size: Double, in context: ModelContext) throws {
        let settings = try settings(in: context)
        settings.primaryCardFontSize = size
        settings.updatedAt = Date()
        try context.save()
    }

    static func setSecondaryCardFontSize(_ size: Double, in context: ModelContext) throws {
        let settings = try settings(in: context)
        settings.secondaryCardFontSize = size
        settings.updatedAt = Date()
        try context.save()
    }

    static func setHomeStatOrder(_ rawValues: [String], in context: ModelContext) throws {
        let settings = try settings(in: context)
        settings.homeStatOrder = rawValues
        settings.hasCustomizedHomeStats = true
        settings.updatedAt = Date()
        try context.save()
    }

    @discardableResult
    static func createCard(
        front: String,
        back: String?,
        note: String = "",
        media: CardMediaDraft = CardMediaDraft(),
        deck: Deck,
        in context: ModelContext
    ) throws -> Card {
        let fields = try normalizedCardFields(front: front, back: back, note: note)
        let card = Card(
            deck: deck,
            deckID: deck.id,
            frontText: fields.front,
            backText: fields.back,
            slotValues: slotValues(front: fields.front, back: fields.back),
            note: fields.note
        )
        context.insert(card)

        let reviewState = ReviewState(deckID: deck.id, cardID: card.id, phase: .new)
        context.insert(reviewState)

        try CardMediaService.apply(media, cardID: card.id, deckID: deck.id, in: context)

        deck.updatedAt = Date()
        try context.save()
        return card
    }

    static func updateCard(
        _ card: Card,
        front: String,
        back: String?,
        note: String,
        media: CardMediaDraft = CardMediaDraft(),
        in context: ModelContext
    ) throws {
        let fields = try normalizedCardFields(front: front, back: back, note: note)
        let hasTextChanges = card.frontText != fields.front || card.backText != fields.back || card.note != fields.note
        let hasMediaChanges = CardMediaService.hasChanges(media)
        guard hasTextChanges || hasMediaChanges else { return }

        card.frontText = fields.front
        card.backText = fields.back
        card.note = fields.note
        card.slotValues = slotValues(front: fields.front, back: fields.back)
        card.updatedAt = Date()

        try CardMediaService.apply(media, cardID: card.id, deckID: card.deckID, in: context)

        card.deck?.updatedAt = card.updatedAt
        try context.save()
    }

    static func deleteCard(_ card: Card, in context: ModelContext) throws {
        try deleteCards([card], in: context)
    }

    /// Deletes several cards at once, saving once. Cards already deleted are left as they are.
    static func deleteCards(_ cards: [Card], in context: ModelContext) throws {
        let cards = cards.filter { $0.deletedAt == nil }
        guard !cards.isEmpty else { return }

        let deletedAt = Date()
        let cardIDs = Set(cards.map(\.id))
        let reviewStates = try context.fetch(FetchDescriptor<ReviewState>())
        for state in reviewStates where cardIDs.contains(state.cardID) {
            softDelete(state, deletedAt: deletedAt)
        }

        for card in cards {
            softDelete(card, deletedAt: deletedAt)
            for asset in try CardMediaService.liveAssets(forCardID: card.id, in: context) {
                CardMediaService.tombstone(asset, at: deletedAt)
            }
            card.deck?.updatedAt = deletedAt
        }
        try context.save()
    }

    static func activeDeck(from decks: [Deck], settings: [AppSettings]) -> Deck? {
        let availableDecks = decks
            .filter { $0.deletedAt == nil }
            .sorted { $0.createdAt < $1.createdAt }
        guard !availableDecks.isEmpty else { return nil }

        let activeDeckID = canonicalSettings(settings)?.activeDeckID
        return availableDecks.first { $0.id == activeDeckID } ?? availableDecks.first
    }

    static func activeCards(in cards: [Card], for deck: Deck?) -> [Card] {
        guard let deck else { return [] }

        return cards.filter { card in
            card.deletedAt == nil && (card.deck?.id == deck.id || card.deckID == deck.id)
        }
    }

    /// The one settings row that counts. Every device that starts empty makes
    /// its own, and sync can bring them all together, so the oldest wins,
    /// by a total order every device agrees on (`SyncReconciler` deletes the rest).
    static func canonicalSettings(_ settings: [AppSettings]) -> AppSettings? {
        settings.min { lhs, rhs in
            lhs.createdAt == rhs.createdAt ? lhs.id.uuidString < rhs.id.uuidString : lhs.createdAt < rhs.createdAt
        }
    }

    static func settings(in context: ModelContext) throws -> AppSettings {
        if let existing = canonicalSettings(try context.fetch(FetchDescriptor<AppSettings>())) {
            return existing
        }

        let settings = AppSettings()
        context.insert(settings)
        return settings
    }

    private static func activeDecks(in context: ModelContext) throws -> [Deck] {
        try context.fetch(FetchDescriptor<Deck>()).filter { $0.deletedAt == nil }
    }

    static func softDelete(_ card: Card, deletedAt: Date) {
        card.deletedAt = deletedAt
        card.updatedAt = deletedAt
    }

    static func softDelete(_ state: ReviewState, deletedAt: Date) {
        state.deletedAt = deletedAt
        state.updatedAt = deletedAt
    }

    static func sanitizedName(_ name: String, fallback: String) -> String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? fallback : trimmedName
    }

    static func sanitizedEmoji(_ emoji: String) -> String {
        let trimmedEmoji = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedEmoji.isEmpty ? "🌎" : String(trimmedEmoji.prefix(1))
    }

    private static func normalizedCardFields(
        front: String,
        back: String?,
        note: String
    ) throws -> (front: String, back: String?, note: String) {
        let frontText = front.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !frontText.isEmpty else {
            throw LexiDataError.emptyCardFront
        }

        let backText = back?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (
            frontText,
            backText?.isEmpty == true ? nil : backText,
            note.trimmingCharacters(in: .whitespacesAndNewlines)
        )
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
