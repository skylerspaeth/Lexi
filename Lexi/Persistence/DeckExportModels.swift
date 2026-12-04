//
//  DeckExportModels.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/11/26.
//

import Foundation
import UniformTypeIdentifiers

/// Version 4 added `ExportedReviewEvent.id`, so a deck imported with its progress keeps its reviews' IDs and
/// they count once in the all-decks stats; the card spec did not change (review history is only in `.lexideck`).
/// Version 3 added `ExportedDeck.voiceSpeed`; the card spec did not change, so cards keep their own version.
/// Version 2 added `ExportedCardAsset.isGenerated`, `ExportedDeck.voiceLanguage` and `ExportedDeck.voice`. The importer still accepts
/// every version back to 1 (`lexiOldestSupportedExportSpecVersion`).
nonisolated let lexiExportSpecVersion = 4
nonisolated let lexiOldestSupportedExportSpecVersion = 1

/// The card spec versions the shape of a card (`ExportedCard` and its assets), separately from the deck/document spec
/// above, so a file that holds only cards (`.lexicards`) changes only when cards do. Every card and asset stamps it.
nonisolated let lexiCardSpecVersion = 2
nonisolated let lexiOldestSupportedCardSpecVersion = 1

/// A `.lexicards` manifest: new cards to add to an existing deck. Only `frontText` is required; the importer
/// creates ids, timestamps and review state itself.
nonisolated struct LexiCardsDocument: Codable {
    var cardSpecVersion: Int
    var cards: [NewCardEntry]
}

nonisolated struct NewCardEntry: Codable {
    var frontText: String
    var backText: String?
    var note: String?
}

nonisolated struct LexiDeckExportDocument: Codable {
    var specVersion: Int
    var exportedAt: Date
    var includesProgress: Bool
    var decks: [ExportedDeck]

    init(exportedAt: Date = Date(), includesProgress: Bool, decks: [ExportedDeck]) {
        self.specVersion = lexiExportSpecVersion
        self.exportedAt = exportedAt
        self.includesProgress = includesProgress
        self.decks = decks
    }
}

nonisolated struct ExportedDeck: Codable, Sendable {
    var specVersion: Int
    var id: UUID
    var name: String
    var emoji: String
    var labelSlots: [LabelSlot]
    var createdAt: Date
    var updatedAt: Date
    var cards: [ExportedCard]
    /// The language whose voice generates this deck's audio (a base code
    /// like "ru"), if the deck has one set (spec version 2).
    var voiceLanguage: String?
    /// Which of that language's voices the deck uses (a voice ID like
    /// "vits-piper-ru_RU-denis-medium"), if it chose one (spec version 2).
    var voice: String?
    /// The speed generated audio starts at (1 is natural), if the deck sets
    /// one (spec version 3).
    var voiceSpeed: Double?

    init(
        id: UUID,
        name: String,
        emoji: String,
        labelSlots: [LabelSlot],
        createdAt: Date,
        updatedAt: Date,
        cards: [ExportedCard],
        voiceLanguage: String? = nil,
        voice: String? = nil,
        voiceSpeed: Double? = nil
    ) {
        self.specVersion = lexiExportSpecVersion
        self.id = id
        self.name = name
        self.emoji = emoji
        self.labelSlots = labelSlots
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.cards = cards
        self.voiceLanguage = voiceLanguage
        self.voice = voice
        self.voiceSpeed = voiceSpeed
    }
}

nonisolated struct ExportedCard: Codable, Sendable {
    var specVersion: Int
    var id: UUID
    var frontText: String
    var backText: String?
    var slotValues: [LabelSlotValue]
    var note: String
    var createdAt: Date
    var updatedAt: Date
    var assets: [ExportedCardAsset]
    /// The card's full review history — the source of truth per §19/20.
    /// `ReviewState` is never exported directly; on import it's rebuilt by
    /// replaying these events, same as the app does locally.
    var reviewEvents: [ExportedReviewEvent]

    init(
        id: UUID,
        frontText: String,
        backText: String?,
        slotValues: [LabelSlotValue],
        note: String,
        createdAt: Date,
        updatedAt: Date,
        assets: [ExportedCardAsset] = [],
        reviewEvents: [ExportedReviewEvent] = []
    ) {
        self.specVersion = lexiCardSpecVersion
        self.id = id
        self.frontText = frontText
        self.backText = backText
        self.slotValues = slotValues
        self.note = note
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.assets = assets
        self.reviewEvents = reviewEvents
    }
}

nonisolated struct ExportedReviewEvent: Codable, Sendable {
    /// The event's own ID (spec version 4), kept on import. Absent in older
    /// files, whose events get new IDs.
    var id: UUID?
    var rating: ReviewRating
    var schedulerKind: SchedulerKind
    var schedulerVersion: String?
    var reviewedAt: Date
    var elapsedDays: Int
    var durationSeconds: Double
    var previousState: ReviewStateSnapshot?
    var resultingState: ReviewStateSnapshot?
}

/// An asset attached to a card. `fileName` names the archive entry holding
/// its bytes (e.g. "assets/<id>.m4a") — this struct only carries metadata,
/// so a card's actual audio data lives alongside the manifest as its own
/// zip entry rather than being base64-inlined into the JSON. Image support
/// (`kind == .image`) is reserved for later (CLAUDE.md §13); only audio is
/// ever populated today.
nonisolated struct ExportedCardAsset: Codable, Sendable {
    var specVersion: Int
    var id: UUID
    var kind: CardAssetKind
    var fileName: String
    var mimeType: String?
    /// Audio only, for now — mirrors `CardAsset.durationSeconds`. Without
    /// this, an imported clip's duration reads as unknown until something
    /// plays it and measures it fresh.
    var durationSeconds: Double?
    /// Whether the app synthesized this clip rather than a person recording
    /// or supplying it (spec version 2). Absent in version 1 files, which
    /// only ever held human-made audio.
    var isGenerated: Bool?

    init(
        id: UUID,
        kind: CardAssetKind,
        fileName: String,
        mimeType: String?,
        durationSeconds: Double? = nil,
        isGenerated: Bool? = nil
    ) {
        self.specVersion = lexiCardSpecVersion
        self.id = id
        self.kind = kind
        self.fileName = fileName
        self.mimeType = mimeType
        self.durationSeconds = durationSeconds
        self.isGenerated = isGenerated
    }
}

/// JSON coding for the manifest embedded in a `.lexideck` archive. Kept separate from
/// `ModelCoding` (used for internal SwiftData blob storage) since this manifest is a
/// portable, human-readable file — ISO8601 dates rather than the default epoch-seconds strategy.
nonisolated enum DeckExportCoding {
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

nonisolated enum DeckImportError: Error, Equatable {
    case unsupportedSpecVersion(found: Int)
    case malformedFile
    case noDecksInFile
    case noCardsInFile
    /// Past one of `DeckImportLimits`.
    case tooLarge
}

extension UTType {
    static var lexiDeck: UTType {
        UTType(exportedAs: "net.skyspa.lexi.deck")
    }

    static var lexiCards: UTType {
        UTType(exportedAs: "net.skyspa.lexi.cards")
    }
}
