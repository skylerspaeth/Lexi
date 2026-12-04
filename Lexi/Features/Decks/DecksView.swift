//
//  DecksView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct DecksView: View {
    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(AppNavigation.self) private var navigation
    @State private var query = ""
    @State private var openedDeck: Deck?
    @State private var isAddingDeck = false
    @State private var deckPendingDeletion: Deck?
    @State private var isImporting = false

    var body: some View {
        List {
            ForEach(shownDecks) { deck in
                // A row tap switches to the deck (single choice, so a checkmark
                // like the switcher menu's, not a multi-select circle); the
                // info button opens it, as in Settings' list of Wi-Fi networks.
                HStack(spacing: 12) {
                    Button {
                        try? LexiDataService.setActiveDeck(deck, in: modelContext)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.tint)
                                .opacity(activeDeck?.id == deck.id ? 1 : 0)
                                .frame(width: 20)

                            Text(deck.emoji)
                                .font(.title2)

                            Text(deck.name)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)

                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        openedDeck = deck
                    } label: {
                        Image(systemName: "info.circle")
                            .font(.title3)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(AppStrings.editDeckTitle)
                }
            }
            .onDelete(perform: requestDeletion)
        }
        .contentMargins(.top, 10, for: .scrollContent)
        .navigationTitle(AppStrings.allDecksTitle)
        .searchable(text: $query)
        .navigationDestination(item: $openedDeck) { DeckCardsView(deck: $0) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isImporting = true
                } label: {
                    Image(systemName: "square.and.arrow.down")
                }
                .accessibilityLabel(AppStrings.importDeckAccessibility)
            }

            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isAddingDeck = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(AppStrings.addDeckAccessibility)
            }
        }
        .deckImportFlow(isPicking: $isImporting)
        .sheet(isPresented: $isAddingDeck) {
            DeckWizardView()
        }
        .alert(
            AppStrings.deleteDeckConfirmationTitle,
            isPresented: isShowingDeleteConfirmation,
            presenting: deckPendingDeletion
        ) { deck in
            Button(AppStrings.deleteTitle, role: .destructive) {
                delete(deck)
            }

            Button(AppStrings.cancelTitle, role: .cancel) {
                deckPendingDeletion = nil
            }
        } message: { deck in
            Text(AppStrings.deleteDeckConfirmationMessage(deckName: deck.name))
        }
    }

    private var availableDecks: [Deck] {
        decks
            .filter { $0.deletedAt == nil }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private var shownDecks: [Deck] {
        query.isEmpty ? availableDecks : availableDecks.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    private var activeDeck: Deck? {
        LexiDataService.activeDeck(from: decks, settings: settings)
    }

    private var isShowingDeleteConfirmation: Binding<Bool> {
        Binding {
            deckPendingDeletion != nil
        } set: { isShowing in
            if !isShowing {
                deckPendingDeletion = nil
            }
        }
    }

    private func requestDeletion(at offsets: IndexSet) {
        guard let index = offsets.first else { return }
        deckPendingDeletion = shownDecks[index]
    }

    private func delete(_ deck: Deck) {
        do {
            try LexiDataService.deleteDeck(deck, in: modelContext)
        } catch {
        }
        deckPendingDeletion = nil
    }
}

#Preview {
    NavigationStack {
        DecksView()
            .environment(AppNavigation())
            .environment(DeckImports())
    }
    .modelContainer(LexiModelContainer.preview)
}
