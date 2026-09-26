//
//  CardsTabView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/24/26.
//

import SwiftData
import SwiftUI

/// The Cards tab: the active deck's card list, with the deck switcher in the
/// toolbar. Deck management is pushed from here when the switcher's "Manage"
/// entry is chosen.
struct CardsTabView: View {
    var deckPicker: DeckPickerController

    @Environment(AppNavigation.self) private var navigation
    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]

    private var activeDeckName: String {
        LexiDataService.activeDeck(from: decks, settings: settings)?.name ?? DeckDisplay.placeholder.name
    }

    var body: some View {
        NavigationStack {
            Group {
                if let deck = LexiDataService.activeDeck(from: decks, settings: settings) {
                    CardListView(deck: deck)
                        .id(deck.id)
                } else {
                    ContentUnavailableView(AppStrings.noDecksTitle, systemImage: "rectangle.stack.badge.plus")
                        .navigationTitle(AppStrings.cardsTitle)
                }
            }
            .background(NavigationItemSubtitleConfigurator(subtitle: activeDeckName))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ActiveDeckPickerButton(controller: deckPicker)
                }
            }
            .manageDecksDestination(for: .cards, navigation: navigation)
        }
    }
}
