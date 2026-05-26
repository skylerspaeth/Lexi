//
//  Card.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation
import SwiftData

@Model
final class Card {
    var id: UUID = UUID()
    var deckID: UUID = UUID()
    var slotValuesData: Data = Data()
    var note: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        deckID: UUID,
        slotValues: [LabelSlotValue] = [],
        note: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.deckID = deckID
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
