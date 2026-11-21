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
    @State private var exportState: ExportDeckState?
    @State private var name: String
    @State private var emoji: String
    @State private var isShowingDeleteConfirmation = false
    @State private var cardFilter = CardFilter()
    @State private var voiceSamples = VoiceSamplePlayer()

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
                DeckCardCountRows(deck: deck)

                NavigationLink(AppStrings.viewAllCardsTitle) {
                    CardListView(deck: deck, filter: $cardFilter)
                }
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
                speed: Binding(
                    get: { deck.voiceSpeed ?? Double(SherpaEngine.Settings().speed) },
                    set: { try? LexiDataService.setVoiceSpeed($0, for: deck, in: modelContext) }
                ),
                player: voiceSamples
            )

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

    private func rename(name: String, emoji: String) {
        try? LexiDataService.renameDeck(deck, name: name, emoji: emoji, in: modelContext)
    }

    private func deleteDeck() {
        try? LexiDataService.deleteDeck(deck, in: modelContext)
        dismiss()
    }
}

/// The deck's card counts. These queries live here, not in `DeckCardsView`, so the page that pushes the card list holds none of
/// its own.
private struct DeckCardCountRows: View {
    let deck: Deck
    @Query private var cards: [Card]
    @Query private var assets: [CardAsset]

    init(deck: Deck) {
        self.deck = deck
        let deckID = deck.id
        _cards = Query(filter: #Predicate<Card> { $0.deckID == deckID && $0.deletedAt == nil })
        _assets = Query(filter: #Predicate<CardAsset> { $0.deckID == deckID && $0.deletedAt == nil })
    }

    var body: some View {
        let cardIDsWithMedia = Set(assets.map(\.cardID))
        LabeledContent(AppStrings.cardsWithMediaTitle, value: "\(cards.filter { cardIDsWithMedia.contains($0.id) }.count)")
        LabeledContent(AppStrings.totalCardsTitle, value: "\(cards.count)")
    }
}

#Preview {
    NavigationStack {
        DeckCardsView(deck: Deck(name: "Spanish", emoji: "🇪🇸"))
    }
    .modelContainer(LexiModelContainer.preview)
}
