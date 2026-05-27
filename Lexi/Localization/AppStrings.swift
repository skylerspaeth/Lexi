//
//  AppStrings.swift
//  Lexi
//
//  Created by Codex on 5/26/26.
//

import Foundation
import SwiftUI

nonisolated enum AppStrings {
    static let appName: LocalizedStringKey = "app.name"
    static let addWordTitle: LocalizedStringKey = "addWord.title"
    static let practiceTitle: LocalizedStringKey = "practice.title"
    static let decksTitle: LocalizedStringKey = "decks.title"
    static let settingsTitle: LocalizedStringKey = "settings.title"
    static let noDecksTitle: LocalizedStringKey = "decks.empty.title"
    static let noDecksAvailable: LocalizedStringKey = "decks.empty.available"
    static let iCloudSyncTitle: LocalizedStringKey = "settings.icloudSync.title"
    static let syncStatusTitle: LocalizedStringKey = "settings.syncStatus.title"
    static let addDeckAccessibility: LocalizedStringKey = "accessibility.addDeck"
    static let settingsAccessibility: LocalizedStringKey = "accessibility.settings"
    static let switchDeckAccessibility: LocalizedStringKey = "accessibility.switchDeck"

    static func localized(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }

    static func currentDeckAccessibility(_ deckName: String) -> String {
        String(
            format: localized("accessibility.currentDeck"),
            locale: Locale.current,
            deckName
        )
    }
}
