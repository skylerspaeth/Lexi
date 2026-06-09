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
    static let manageDecksTitle: LocalizedStringKey = "decks.manage.title"
    static let addDeckTitle: LocalizedStringKey = "decks.add.title"
    static let renameDeckTitle: LocalizedStringKey = "decks.rename.title"
    static let deckNameTitle: LocalizedStringKey = "decks.name.title"
    static let deckEmojiTitle: LocalizedStringKey = "decks.emoji.title"
    static let activeDeckTitle: LocalizedStringKey = "home.activeDeck.title"
    static let cardsInDeckTitle: LocalizedStringKey = "home.cardsInDeck.title"
    static let dueTodayTitle: LocalizedStringKey = "home.dueToday.title"
    static let newCardsTitle: LocalizedStringKey = "home.newCards.title"
    static let frontTextTitle: LocalizedStringKey = "addWord.front.title"
    static let frontTextPrompt: LocalizedStringKey = "addWord.front.prompt"
    static let backTextTitle: LocalizedStringKey = "addWord.back.title"
    static let backTextPrompt: LocalizedStringKey = "addWord.back.prompt"
    static let practiceEmptyTitle: LocalizedStringKey = "practice.empty.title"
    static let showAnswerTitle: LocalizedStringKey = "practice.showAnswer.title"
    static let noAnswerTitle: LocalizedStringKey = "practice.noAnswer.title"
    static let saveTitle: LocalizedStringKey = "action.save"
    static let cancelTitle: LocalizedStringKey = "action.cancel"
    static let savedTitle: LocalizedStringKey = "action.saved"
    static let iCloudSyncTitle: LocalizedStringKey = "settings.icloudSync.title"
    static let syncStatusTitle: LocalizedStringKey = "settings.syncStatus.title"
    static let addDeckAccessibility: LocalizedStringKey = "accessibility.addDeck"
    static let renameDeckAccessibility: LocalizedStringKey = "accessibility.renameDeck"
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

    static func cardCount(_ count: Int) -> String {
        String.localizedStringWithFormat(localized("home.cardsInDeck.count"), count)
    }
}
