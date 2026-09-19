//
//  Deck.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation
import SwiftData

@Model
final class Deck {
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

    init(
        id: UUID = UUID(),
        name: String,
        emoji: String,
        labelSlots: [LabelSlot] = .languageLearningDefaults,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil,
        lastActiveAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.labelSlotsData = ModelCoding.encode(labelSlots)
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
        self.lastActiveAt = lastActiveAt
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
