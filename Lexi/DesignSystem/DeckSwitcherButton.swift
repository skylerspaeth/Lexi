//
//  DeckSwitcherButton.swift
//  Lexi
//
//  Created by Skyler Spaeth on 11/18/26.
//

import SwiftData
import SwiftUI

/// The deck switcher for any deck-scoped screen's toolbar: a system `Menu`, so
/// it opens, stretches and morphs like every other Liquid Glass control.
///
/// It lists the most recently active decks, with the active one checked, and
/// leads to two screens: all the decks (to find one that isn't listed, or to
/// manage them) and the active deck's own settings.
///
/// The decks are `Toggle`s rather than buttons so the system treats the
/// checkmark as a selection state and reserves its column on every row, which
/// keeps the emoji aligned. A checkmark drawn inside a button's label indents
/// only that row.
struct DeckSwitcherButton: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppNavigation.self) private var navigation
    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]

    private static let recentCount = 5

    var body: some View {
        let activeDeck = LexiDataService.activeDeck(from: decks, settings: settings)

        Menu {
            Section(AppStrings.recentDecksTitle) {
                ForEach(recentDecks(activeDeck: activeDeck)) { deck in
                    Toggle(isOn: Binding(
                        get: { deck.id == activeDeck?.id },
                        set: { _ in try? LexiDataService.setActiveDeck(deck, in: modelContext) }
                    )) {
                        Text(verbatim: "\(deck.emoji)  \(deck.name)")
                    }
                }
            }

            // A control group is drawn as its own row of buttons, so these
            // don't reserve a checkmark column they could never use.
            ControlGroup {
                Button(AppStrings.allDecksTitle, systemImage: "rectangle.stack", action: navigation.showAllDecks)
                Button(AppStrings.editDeckTitle, systemImage: "wrench", action: navigation.showActiveDeckSettings)
            }
        } label: {
            CurrentDeckBadge(deck: display(of: activeDeck))
        }
        .accessibilityLabel(AppStrings.switchDeckAccessibility)
        .accessibilityValue(display(of: activeDeck).name)
    }

    private func recentDecks(activeDeck: Deck?) -> [Deck] {
        Array(LexiDataService.decksByRecentActivity(decks, activeDeckID: activeDeck?.id).prefix(Self.recentCount))
    }

    private func display(of deck: Deck?) -> DeckDisplay {
        deck.map { DeckDisplay(id: $0.id, emoji: $0.emoji, name: $0.name) } ?? .placeholder
    }
}
