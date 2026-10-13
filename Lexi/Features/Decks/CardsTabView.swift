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
    @State private var cardFilter = CardFilter()

    private var activeDeckName: String {
        LexiDataService.activeDeck(from: decks, settings: settings)?.name ?? DeckDisplay.placeholder.name
    }

    /// Takes a filter handed over by a Home stat tile. Also run on appear,
    /// since the tile may have asked before this tab was ever shown.
    private func applyPendingFilter() {
        guard let pending = navigation.pendingCardFilter else { return }
        cardFilter = pending
        navigation.pendingCardFilter = nil
    }

    var body: some View {
        NavigationStack {
            Group {
                if let deck = LexiDataService.activeDeck(from: decks, settings: settings) {
                    CardListView(deck: deck, filter: $cardFilter)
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
            .onAppear(perform: applyPendingFilter)
            .onChange(of: navigation.pendingCardFilter) { applyPendingFilter() }
            // A filter chosen for one deck shouldn't carry over to another.
            .onChange(of: LexiDataService.activeDeck(from: decks, settings: settings)?.id) {
                cardFilter = CardFilter()
            }
        }
    }
}
