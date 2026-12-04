//
//  Deck.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation
import SwiftData

@Model
nonisolated final class Deck {
    var id: UUID = UUID()
    var name: String = ""
    var emoji: String = "🌎"
    var labelSlotsData: Data = Data()
    @Relationship(deleteRule: .nullify, inverse: \Card.deck)
    var cards: [Card]? = []
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var deletedAt: Date?
    /// When this deck was last made the active deck. Only used to order the
    /// deck switcher, so it is deliberately separate from `updatedAt`
    /// (switching decks isn't an edit of the deck). Optional so stores that
    /// predate it migrate without a value.
    var lastActiveAt: Date?
    /// The language (a base code like "ru") whose neural voice is used to
    /// generate audio for this deck's cards. Optional: with none chosen,
    /// generating audio asks the user to pick one in the deck's settings.
    var voiceLanguageCode: String?
    /// Which of that language's voices to use (a `VoicePack.id`). Nil means
    /// none chosen yet, which is the same as having the language's only voice
    /// when it has just one.
    var voiceID: String?
    /// The speed generated audio starts at in the Generate sheet (1 is the
    /// voice's natural pace). Nil means the default.
    var voiceSpeed: Double?
    /// A little slower than natural, which suits learners.
    static let defaultVoiceSpeed = 0.8
    /// Nothing faster than natural: speeding up cut off the ends of clips, and a learner wants it slower if anything.
    static let voiceSpeedRange = 0.5...1.0
    /// How many cards not yet practiced are brought into Practice each day.
    var newCardsPerDay: Int = Deck.defaultNewCardsPerDay
    static let defaultNewCardsPerDay = 10

    /// The speed the Generate sheet starts at. A deck saved faster than the range allows (before speeds were capped) starts at 1.
    var startingVoiceSpeed: Double {
        min(voiceSpeed ?? Deck.defaultVoiceSpeed, Deck.voiceSpeedRange.upperBound)
    }
    /// New cards allowed on top of that, on the study day of
    /// `extraNewCardsGrantedAt` only ("Learn More New Cards").
    var extraNewCards: Int = 0
    var extraNewCardsGrantedAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        emoji: String,
        labelSlots: [LabelSlot] = .languageLearningDefaults,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil,
        lastActiveAt: Date? = nil,
        voiceLanguageCode: String? = nil,
        voiceID: String? = nil,
        voiceSpeed: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.labelSlotsData = ModelCoding.encode(labelSlots)
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
        self.lastActiveAt = lastActiveAt
        self.voiceLanguageCode = voiceLanguageCode
        self.voiceID = voiceID
        self.voiceSpeed = voiceSpeed
    }

    /// The voice generated audio is spoken in, if the deck has a voice
    /// language the app has a voice for.
    var voicePack: VoicePack? {
        VoicePack.resolve(languageCode: voiceLanguageCode, voiceID: voiceID)
    }

    var labelSlots: [LabelSlot] {
        get {
            ModelCoding.decode([LabelSlot].self, from: labelSlotsData, default: .languageLearningDefaults)
        }
        set {
            labelSlotsData = ModelCoding.encode(newValue)
            updatedAt = Date()
        }
    }
}
