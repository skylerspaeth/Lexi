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
    @Environment(SyncMonitor.self) private var syncMonitor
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
        // A device that starts empty and can reach iCloud waits for the first
        // import before making its own starting deck, or the account would end
        // up with two. The wait is capped in case iCloud never answers.
        .task(id: syncMonitor.isSettledForFirstRun) {
            if !syncMonitor.isSettledForFirstRun, decks.isEmpty {
                guard (try? await Task.sleep(for: .seconds(10))) != nil else { return }
            }
            try? AppBootstrapService.ensureDefaultData(in: modelContext)
        }
        // Other devices' changes just merged in (or the app came back): repair
        // what the merge leaves. A burst of imports becomes one pass.
        .task(id: Reconcile(importGeneration: syncMonitor.importGeneration, isActive: scenePhase == .active)) {
            guard scenePhase == .active, (try? await Task.sleep(for: .seconds(1))) != nil else { return }
            _ = try? SyncReconciler.reconcile(in: modelContext)
        }
        // Voices follow the decks: any deck's voice language being set,
        // changed, imported, synced in, or its deck deleted lands here. Coming
        // back to the app re-runs it, which retries a download that failed.
        .task(id: VoiceSync(packIDs: requiredVoicePacks.map(\.id), isActive: scenePhase == .active)) {
            guard scenePhase == .active else { return }
            VoicePackStore.shared.reconcile(requiredPacks: requiredVoicePacks)
        }
    }

    private struct Reconcile: Equatable {
        let importGeneration: Int
        let isActive: Bool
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
        .environment(SyncMonitor())
}
