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
    @State private var cardFilter = CardFilter()
    @State private var voiceSamples = VoiceSamplePlayer()

    init(deck: Deck) {
        self.deck = deck
        let deckID = deck.id
        _assets = Query(filter: #Predicate<CardAsset> { $0.deckID == deckID && $0.deletedAt == nil })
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

            DeckVoiceSection(
                languageCode: Binding(
                    get: { deck.voiceLanguageCode },
                    set: { try? LexiDataService.setVoice(languageCode: $0, voiceID: deck.voiceID, for: deck, in: modelContext) }
                ),
                voiceID: Binding(
                    get: { deck.voiceID },
                    set: { try? LexiDataService.setVoice(languageCode: deck.voiceLanguageCode, voiceID: $0, for: deck, in: modelContext) }
                ),
                player: voiceSamples
            )

            Section(AppStrings.cardsTitle) {
                LabeledContent(AppStrings.cardsWithMediaTitle, value: "\(cardsWithMediaCount)")
                LabeledContent(AppStrings.totalCardsTitle, value: "\(activeCards.count)")

                NavigationLink(AppStrings.viewAllCardsTitle) {
                    CardListView(deck: deck, filter: $cardFilter)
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
        .onDisappear { voiceSamples.finish() }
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
        // `assets` is already scoped to this deck's live assets (see init).
        let cardIDsWithMedia = Set(assets.map(\.cardID))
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
