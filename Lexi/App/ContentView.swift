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
    @State private var navigation = AppNavigation()
    /// A file the system opened in Lexi (AirDrop, Files, Mail); each import flow shows its own sheet right where the user is.
    @State private var openedDeckURL: URL?
    @State private var openedCardsURL: URL?

    var body: some View {
        TabView(selection: $navigation.selectedTab) {
            Tab(value: AppTab.home) {
                HomeView()
            } label: {
                tabLabel(AppStrings.homeTab, systemImage: "house")
            }

            Tab(value: AppTab.add) {
                AddWordView()
            } label: {
                tabLabel(AppStrings.addWordTitle, systemImage: "plus")
            }

            Tab(value: AppTab.cards) {
                CardsTabView()
            } label: {
                tabLabel(AppStrings.cardsTitle, systemImage: "rectangle.stack")
            }
        }
        .completionToast(isPresented: $navigation.isShowingImportToast, message: AppStrings.importCompleteToast)
        .onOpenURL { url in
            if url.pathExtension.lowercased() == "lexicards" {
                openedCardsURL = url
            } else {
                openedDeckURL = url
            }
        }
        .deckImportFlow(isPicking: .constant(false), openedURL: $openedDeckURL)
        .cardsImportFlow(isPicking: .constant(false), openedURL: $openedCardsURL)
        // Last of the modifiers that read it, so the import flows above can see it too.
        .environment(navigation)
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
}

#Preview {
    ContentView()
        .modelContainer(LexiModelContainer.preview)
}
