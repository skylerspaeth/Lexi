//
//  Card.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation
import SwiftData

@Model
nonisolated final class Card {
    var id: UUID = UUID()
    var deck: Deck?
    var deckID: UUID = UUID()
    var frontText: String = ""
    var backText: String?
    var slotValuesData: Data = Data()
    var note: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        deck: Deck? = nil,
        deckID: UUID,
        frontText: String = "",
        backText: String? = nil,
        slotValues: [LabelSlotValue] = [],
        note: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.deck = deck
        self.deckID = deckID
        self.frontText = frontText
        self.backText = backText
        self.slotValuesData = ModelCoding.encode(slotValues)
        self.note = note
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    var slotValues: [LabelSlotValue] {
        get {
            ModelCoding.decode([LabelSlotValue].self, from: slotValuesData, default: [])
        }
        set {
            slotValuesData = ModelCoding.encode(newValue)
            updatedAt = Date()
        }
    }
}
