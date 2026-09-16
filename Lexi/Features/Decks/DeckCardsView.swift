//
//  DeckCardsView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 7/1/26.
//

import SwiftData
import SwiftUI

struct DeckCardsView: View {
    let deck: Deck

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var cards: [Card]
    @Query private var assets: [CardAsset]
    @State private var exportState: ExportDeckState?
    @State private var name: String
    @State private var emoji: String
    @State private var isShowingDeleteConfirmation = false

    init(deck: Deck) {
        self.deck = deck
        _name = State(initialValue: deck.name)
        _emoji = State(initialValue: deck.emoji)
    }

    var body: some View {
        List {
            Section(AppStrings.deckNameAndIconSectionTitle) {
                DeckNameAndIconField(
                    name: $name,
                    emoji: $emoji,
                    onNameChange: { rename(name: $0, emoji: emoji) },
                    onEmojiChange: { rename(name: name, emoji: $0) }
                )
            }

            Section(AppStrings.cardsTitle) {
                LabeledContent(AppStrings.cardsWithMediaTitle, value: "\(cardsWithMediaCount)")
                LabeledContent(AppStrings.totalCardsTitle, value: "\(activeCards.count)")

                NavigationLink(AppStrings.viewAllCardsTitle) {
                    CardListView(deck: deck)
                }
            }

            Section(AppStrings.deckManagementTitle) {
                Button(AppStrings.deleteDeckTitle, role: .destructive) {
                    isShowingDeleteConfirmation = true
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .dismissesKeyboardOnBackgroundTap()
        .navigationTitle(AppStrings.editDeckTitle)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    exportState = ExportDeckState(deck: deck)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel(AppStrings.exportDeckAccessibility)
            }
        }
        .sheet(item: $exportState) { state in
            ExportDeckSheet(state: state)
        }
        .alert(
            AppStrings.deleteDeckConfirmationTitle,
            isPresented: $isShowingDeleteConfirmation
        ) {
            Button(AppStrings.deleteTitle, role: .destructive) {
                deleteDeck()
            }

            Button(AppStrings.cancelTitle, role: .cancel) {}
        } message: {
            Text(AppStrings.deleteDeckConfirmationMessage)
        }
    }

    private var activeCards: [Card] {
        LexiDataService.activeCards(in: cards, for: deck)
            .sorted { $0.createdAt < $1.createdAt }
    }

    private var cardsWithMediaCount: Int {
        let cardIDsWithMedia = Set(
            assets
                .filter { $0.deckID == deck.id && $0.deletedAt == nil }
                .map(\.cardID)
        )
        return activeCards.filter { cardIDsWithMedia.contains($0.id) }.count
    }

    private func rename(name: String, emoji: String) {
        try? LexiDataService.renameDeck(deck, name: name, emoji: emoji, in: modelContext)
    }

    private func deleteDeck() {
        try? LexiDataService.deleteDeck(deck, in: modelContext)
        dismiss()
    }
}

#Preview {
    NavigationStack {
        DeckCardsView(deck: Deck(name: "Spanish", emoji: "🇪🇸"))
    }
    .modelContainer(LexiModelContainer.preview)
}
