//
//  AppNavigation.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/24/26.
//

import Observation
import SwiftUI

enum AppTab: Hashable {
    case home
    case add
    case cards
}

/// Cross-tab navigation state: which tab is showing, and which tab's stack
/// the "Manage decks" screen should be pushed onto.
@MainActor
@Observable
final class AppNavigation {
    var selectedTab: AppTab = .home
    /// Keyed by tab so that switching tabs while My Decks is pushed doesn't
    /// pop it: only the tab that asked for it presents it.
    var decksDestinationTab: AppTab?
    /// A filter the Cards tab should apply the next time it looks, set by the
    /// Home stat tiles. An empty filter is a request to clear the filter.
    var pendingCardFilter: CardFilter?

    func showCards(filter: CardFilter) {
        pendingCardFilter = filter
        selectedTab = .cards
    }

    func showManageDecks() {
        decksDestinationTab = selectedTab
    }
}

extension View {
    /// Lets the deck switcher's "Manage" entry push My Decks onto this tab's
    /// navigation stack. Apply to each tab's stack root.
    func manageDecksDestination(for tab: AppTab, navigation: AppNavigation) -> some View {
        navigationDestination(
            isPresented: Binding(
                get: { navigation.decksDestinationTab == tab },
                set: { isShowing in
                    if !isShowing, navigation.decksDestinationTab == tab {
                        navigation.decksDestinationTab = nil
                    }
                }
            )
        ) {
            DecksView()
        }
    }
}
