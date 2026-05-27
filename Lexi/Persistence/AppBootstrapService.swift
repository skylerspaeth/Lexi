//
//  AppBootstrapService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation
import SwiftData

enum AppBootstrapService {
    static func ensureDefaultData(in context: ModelContext) throws {
        let settings = try context.fetch(FetchDescriptor<AppSettings>()).first ?? AppSettings()
        let decks = try context.fetch(FetchDescriptor<Deck>()).filter { $0.deletedAt == nil }

        if settings.modelContext == nil {
            context.insert(settings)
        }

        if decks.isEmpty {
            let deck = Deck(name: AppStrings.localized("decks.defaultName"), emoji: "🌎")
            context.insert(deck)
            settings.activeDeckID = deck.id
            settings.updatedAt = Date()
        } else if settings.activeDeckID == nil || !decks.contains(where: { $0.id == settings.activeDeckID }) {
            settings.activeDeckID = decks.first?.id
            settings.updatedAt = Date()
        }

        try context.save()
    }
}
