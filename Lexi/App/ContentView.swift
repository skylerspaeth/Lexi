//
//  ContentView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import OSLog
import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SyncMonitor.self) private var syncMonitor
    @Query private var decks: [Deck]
    @State private var navigation = AppNavigation()
    @State private var deckImports = DeckImports()
    /// A file the system opened in Lexi (AirDrop, Files, Mail); each import flow shows its own sheet right where the user is.
    @State private var openedDeckURL: URL?
    @State private var openedCardsURL: URL?
    /// Nil until the first change is handled; `shown` is what is on screen.
    @State private var screen: RootScreen?
    @State private var isInCloud = false
    @State private var hasStartedSetup = false
    @State private var hasAnsweredArrival = false
    @State private var isPickingDeck = false

    var body: some View {
        // A ZStack, not a Group: a Group hands its modifiers to each screen, so
        // changing screens would tear down an open import sheet.
        ZStack {
            switch shown {
            case .welcome:
                wizard(showsWelcome: true)
            case .setup:
                wizard()
            case .fetching:
                FetchingDecksView {
                    show(RootScreen.afterFetching(facts))
                    // They chose not to wait, so decks arriving later don't move them.
                    hasStartedSetup = screen == .setup
                }
            case .tabs:
                tabs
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
        .deckImportFlow(isPicking: $isPickingDeck, openedURL: $openedDeckURL) { show(.tabs) }
        // A cards file needs a deck to go into, so until there is one it waits.
        .cardsImportFlow(isPicking: .constant(false), openedURL: shown == .tabs ? $openedCardsURL : .constant(nil))
        // Last of the modifiers that read them, so the import flows above can see them too.
        .environment(navigation)
        .environment(deckImports)
        .alert(
            AppStrings.arrivedDecksTitle,
            // A deck being imported lands before its import moves on to the tabs; it hasn't arrived from iCloud.
            isPresented: .constant(
                !hasAnsweredArrival && !deckImports.isImporting && RootScreen.offersArrivedDecks(on: shown, facts)
            )
        ) {
            Button(AppStrings.arrivedDecksGo) {
                hasAnsweredArrival = true
                hasStartedSetup = false
            }
            Button(AppStrings.arrivedDecksKeep, role: .cancel) { hasAnsweredArrival = true }
        } message: {
            Text(AppStrings.arrivedDecksMessage)
        }
        .onChange(of: facts, initial: true) { show(.next(after: screen, facts)) }
        // Only a launch with no decks at all asks iCloud. Nothing waits for the answer.
        .task(id: shown == .welcome && syncMonitor.state.account == .available) {
            guard shown == .welcome, syncMonitor.state.account == .available else { return }
            let log = Logger(subsystem: "net.skyspa.Lexi", category: "sync")
            let start = Date()
            do {
                isInCloud = try await CloudDataCheck.hasUserData()
                log.info("iCloud holds data: \(isInCloud), answered in \(Date().timeIntervalSince(start)) s")
            } catch {
                log.info("iCloud gave no answer after \(Date().timeIntervalSince(start)) s: \(error)")
            }
        }
        // Other devices' changes just merged in (or the app came back): repair
        // what the merge leaves. A burst of imports becomes one pass.
        .task(id: Reconcile(importGeneration: syncMonitor.importGeneration, isActive: scenePhase == .active)) {
            guard scenePhase == .active, (try? await Task.sleep(for: .seconds(1))) != nil else { return }
            _ = try? await SyncReconciler.reconcile(in: modelContext)
        }
        // Voices follow the decks: any deck's voice language being set,
        // changed, imported, synced in, or its deck deleted lands here. Coming
        // back to the app re-runs it, which retries a download that failed.
        .task(id: VoiceSync(packIDs: requiredVoicePacks.map(\.id), isActive: scenePhase == .active)) {
            guard scenePhase == .active else { return }
            VoicePackStore.shared.reconcile(requiredPacks: requiredVoicePacks)
        }
    }

    private var tabs: some View {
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
    }

    private func wizard(showsWelcome: Bool = false) -> some View {
        DeckWizardView(
            showsWelcome: showsWelcome, onImport: { isPickingDeck = true }, hasStarted: $hasStartedSetup
        ) { show(.tabs) }
    }

    private var facts: RootScreen.Facts {
        RootScreen.Facts(
            hasLiveDeck: decks.contains { $0.deletedAt == nil },
            hasDeck: !decks.isEmpty,
            isImporting: syncMonitor.state.isImporting,
            isOnline: syncMonitor.state.isOnline,
            isInCloud: isInCloud,
            hasStartedSetup: hasStartedSetup
        )
    }

    private var shown: RootScreen {
        screen ?? .next(after: nil, facts)
    }

    private func show(_ next: RootScreen) {
        guard next != screen else { return }
        // A rebuilt TabView must not come back with All Decks or Edit Deck pushed.
        if next != .tabs { navigation = AppNavigation() }
        hasStartedSetup = false
        hasAnsweredArrival = false
        screen = next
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
