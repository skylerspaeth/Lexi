//
//  LabelSlot.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation

nonisolated struct LabelSlot: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var title: String
    var prompt: String

    init(id: String, title: String, prompt: String) {
        self.id = id
        self.title = title
        self.prompt = prompt
    }
}

nonisolated struct LabelSlotValue: Codable, Hashable, Identifiable, Sendable {
    var id: String { slotID }
    var slotID: String
    var value: String

    init(slotID: String, value: String) {
        self.slotID = slotID
        self.value = value
    }
}

extension Array where Element == LabelSlot {
    static let languageLearningDefaults: [LabelSlot] = [
        LabelSlot(id: "target", title: "Target", prompt: "Word or phrase"),
        LabelSlot(id: "meaning", title: "Meaning", prompt: "Meaning"),
        LabelSlot(id: "context", title: "Context", prompt: "Example or note")
    ]
}
