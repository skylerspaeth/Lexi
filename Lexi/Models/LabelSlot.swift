//
//  LabelSlot.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation

nonisolated struct LabelSlot: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var titleKey: String
    var promptKey: String

    var title: String {
        AppStrings.localized(titleKey)
    }

    var prompt: String {
        AppStrings.localized(promptKey)
    }

    init(id: String, titleKey: String, promptKey: String) {
        self.id = id
        self.titleKey = titleKey
        self.promptKey = promptKey
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case prompt
        case titleKey
        case promptKey
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedID = try container.decode(String.self, forKey: .id)
        let defaultKeys = Self.defaultLocalizationKeys[decodedID]

        id = decodedID
        titleKey = try container.decodeIfPresent(String.self, forKey: .titleKey)
            ?? defaultKeys?.titleKey
            ?? container.decodeIfPresent(String.self, forKey: .title)
            ?? ""
        promptKey = try container.decodeIfPresent(String.self, forKey: .promptKey)
            ?? defaultKeys?.promptKey
            ?? container.decodeIfPresent(String.self, forKey: .prompt)
            ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(id, forKey: .id)
        try container.encode(titleKey, forKey: .titleKey)
        try container.encode(promptKey, forKey: .promptKey)
    }

    private static let defaultLocalizationKeys: [String: (titleKey: String, promptKey: String)] = [
        "target": ("labelSlot.target.title", "labelSlot.target.prompt"),
        "meaning": ("labelSlot.meaning.title", "labelSlot.meaning.prompt"),
        "context": ("labelSlot.context.title", "labelSlot.context.prompt")
    ]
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
    nonisolated static let languageLearningDefaults: [LabelSlot] = [
        LabelSlot(id: "target", titleKey: "labelSlot.target.title", promptKey: "labelSlot.target.prompt"),
        LabelSlot(id: "meaning", titleKey: "labelSlot.meaning.title", promptKey: "labelSlot.meaning.prompt"),
        LabelSlot(id: "context", titleKey: "labelSlot.context.title", promptKey: "labelSlot.context.prompt")
    ]
}
