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
    @Environment(\.scenePhase) private var scenePhase
    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]
    @State private var navigation = AppNavigation()
    @State private var deckPicker = DeckPickerController()

    var body: some View {
        TabView(selection: $navigation.selectedTab) {
            Tab(value: AppTab.home) {
                HomeView(deckPicker: deckPicker)
            } label: {
                tabLabel(AppStrings.homeTab, systemImage: "house")
            }

            Tab(value: AppTab.add) {
                AddWordView(deckPicker: deckPicker)
            } label: {
                tabLabel(AppStrings.addWordTitle, systemImage: "plus")
            }

            Tab(value: AppTab.cards) {
                CardsTabView(deckPicker: deckPicker)
            } label: {
                tabLabel(AppStrings.cardsTitle, systemImage: "rectangle.stack")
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
        // Voices follow the decks: any deck's voice language being set,
        // changed, imported, synced in, or its deck deleted lands here. Coming
        // back to the app re-runs it, which retries a download that failed.
        .task(id: VoiceSync(packIDs: requiredVoicePacks.map(\.id), isActive: scenePhase == .active)) {
            guard scenePhase == .active else { return }
            VoicePackStore.shared.reconcile(requiredPacks: requiredVoicePacks)
        }
    }

    private struct VoiceSync: Equatable {
        let packIDs: [String]
        let isActive: Bool
    }

    private var requiredVoicePacks: [VoicePack] {
        VoicePackStore.requiredPacks(for: decks)
    }

    /// The tabs show only their icons, which the tab bar centres. The title
    /// stays as the accessibility label.
    private func tabLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
        Image(systemName: systemImage)
            .accessibilityLabel(title)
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
