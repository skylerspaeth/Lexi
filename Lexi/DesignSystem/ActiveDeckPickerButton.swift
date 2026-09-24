//
//  ActiveDeckPickerButton.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/24/26.
//

import SwiftData
import SwiftUI

/// The deck switcher button for any deck-scoped screen's toolbar. It looks up
/// the active deck itself so each tab doesn't repeat that plumbing.
struct ActiveDeckPickerButton: View {
    var controller: DeckPickerController

    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]

    var body: some View {
        DeckPickerButton(controller: controller, currentDeck: currentDeck)
    }

    private var currentDeck: DeckDisplay {
        guard let deck = LexiDataService.activeDeck(from: decks, settings: settings) else {
            return .placeholder
        }
        return DeckDisplay(id: deck.id, emoji: deck.emoji, name: deck.name)
    }
}
