//
//  AppNavigation.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/24/26.
//

import Observation
import SwiftData
import SwiftUI

enum AppTab: Hashable {
    case home
    case add
    case cards
}

/// Cross-tab navigation state: which tab is showing, and which tab's stack
/// the "All Decks" screen should be pushed onto.
@MainActor
@Observable
final class AppNavigation {
    var selectedTab: AppTab = .home
    /// Keyed by tab so that switching tabs while All Decks is pushed doesn't
    /// pop it: only the tab that asked for it presents it.
    var allDecksDestinationTab: AppTab?
    /// Same, for the active deck's own settings page.
    var deckSettingsDestinationTab: AppTab?
    /// A filter the Cards tab should apply the next time it looks, set by the
    /// Home stat tiles. An empty filter is a request to clear the filter.
    var pendingCardFilter: CardFilter?
    /// The "Import Complete" popup. It lives here, and is drawn by `ContentView` over the whole app, so it is centered on the screen
    /// rather than on whichever list or page the import happened in.
    var isShowingImportToast = false

    /// Goes to the Cards tab with `filter` applied. Deck screens pushed on the
    /// Cards tab itself are popped, so the list isn't left hidden behind them.
    /// Screens pushed on another tab stay, so coming back to that tab finds
    /// the user where they left it.
    func showCards(filter: CardFilter) {
        if allDecksDestinationTab == .cards { allDecksDestinationTab = nil }
        if deckSettingsDestinationTab == .cards { deckSettingsDestinationTab = nil }
        pendingCardFilter = filter
        selectedTab = .cards
    }

    func showAllDecks() {
        allDecksDestinationTab = selectedTab
    }

    func showActiveDeckSettings() {
        deckSettingsDestinationTab = selectedTab
    }
}

extension View {
    /// Lets the deck switcher's "All Decks" and "Edit Deck" entries push their
    /// screens onto this tab's navigation stack. Apply to each tab's stack root.
    func deckSwitcherDestinations(for tab: AppTab, navigation: AppNavigation) -> some View {
        navigationDestination(
            isPresented: Binding(
                get: { navigation.allDecksDestinationTab == tab },
                set: { isShowing in
                    if !isShowing, navigation.allDecksDestinationTab == tab {
                        navigation.allDecksDestinationTab = nil
                    }
                }
            )
        ) {
            DecksView()
        }
        .navigationDestination(
            isPresented: Binding(
                get: { navigation.deckSettingsDestinationTab == tab },
                set: { isShowing in
                    if !isShowing, navigation.deckSettingsDestinationTab == tab {
                        navigation.deckSettingsDestinationTab = nil
                    }
                }
            )
        ) {
            ActiveDeckSettingsView()
        }
    }
}

private struct ActiveDeckSettingsView: View {
    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]

    var body: some View {
        if let deck = LexiDataService.activeDeck(from: decks, settings: settings) {
            DeckCardsView(deck: deck)
        }
    }
}
