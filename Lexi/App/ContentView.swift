//
//  ContentView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]
    @State private var navigation = AppNavigation()
    @State private var deckPicker = DeckPickerController()

    var body: some View {
        TabView(selection: $navigation.selectedTab) {
            Tab(AppStrings.homeTab, systemImage: "house", value: AppTab.home) {
                HomeView(deckPicker: deckPicker)
            }

            Tab(AppStrings.addWordTitle, systemImage: "plus", value: AppTab.add) {
                AddWordView(deckPicker: deckPicker)
            }

            Tab(AppStrings.cardsTitle, systemImage: "rectangle.stack", value: AppTab.cards) {
                CardsTabView(deckPicker: deckPicker)
            }
        }
        .environment(navigation)
        // Over the whole tab view, tab bar and navigation bars included, so the
        // deck panel can open from any tab's toolbar button.
        .overlay {
            DeckPickerOverlay(
                controller: deckPicker,
                decks: recentDecks.map { DeckPickerEntry(id: $0.id, emoji: $0.emoji, name: $0.name) },
                activeDeckID: activeDeck?.id,
                onSelect: selectDeck(withID:),
                onManage: navigation.showManageDecks
            )
        }
        .task {
            try? AppBootstrapService.ensureDefaultData(in: modelContext)
        }
    }

    private func selectDeck(withID id: UUID) {
        guard let deck = decks.first(where: { $0.id == id && $0.deletedAt == nil }) else { return }
        try? LexiDataService.setActiveDeck(deck, in: modelContext)
    }

    /// Decks as the switcher lists them: active first, then most recently active.
    private var recentDecks: [Deck] {
        LexiDataService.decksByRecentActivity(decks, activeDeckID: activeDeck?.id)
    }

    private var activeDeck: Deck? {
        LexiDataService.activeDeck(from: decks, settings: settings)
    }
}

#Preview {
    ContentView()
        .modelContainer(LexiModelContainer.preview)
}
