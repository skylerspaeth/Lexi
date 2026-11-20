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
                // trailing button opens it.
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
                        Image(systemName: "gearshape")
                            .font(.title3)
                    }
                    .buttonStyle(FilledWhenPressedButtonStyle())
                    .accessibilityLabel(AppStrings.editDeckTitle)
                }
            }
            .onDelete(perform: requestDeletion)

            if availableDecks.isEmpty {
                ContentUnavailableView(AppStrings.noDecksTitle, systemImage: "rectangle.stack.badge.plus")
            }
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
            DeckEditorSheet { name, emoji, voiceLanguage, voiceID in
                save(name: name, emoji: emoji, voiceLanguage: voiceLanguage, voiceID: voiceID)
            }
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
        } message: { _ in
            Text(AppStrings.deleteDeckConfirmationMessage)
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

    private func save(name: String, emoji: String, voiceLanguage: String?, voiceID: String?) {
        do {
            try LexiDataService.createDeck(
                name: name,
                emoji: emoji,
                voiceLanguageCode: voiceLanguage,
                voiceID: voiceID,
                in: modelContext
            )
        } catch {
        }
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

private struct DeckEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var emoji = "🌎"
    @State private var voiceLanguage: String?
    @State private var voiceID: String?
    @State private var voiceSamples = VoiceSamplePlayer()
    /// Once the user picks a voice themselves, the name no longer chooses one
    /// for them.
    @State private var hasChosenVoiceLanguage = false
    let onSave: (String, String, String?, String?) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DeckNameAndIconField(name: $name, emoji: $emoji, onNameCommit: suggestVoiceLanguage)
                }

                DeckVoiceSection(
                    languageCode: Binding(
                        get: { voiceLanguage },
                        set: { newValue in
                            voiceLanguage = newValue
                            hasChosenVoiceLanguage = true
                        }
                    ),
                    voiceID: $voiceID,
                    player: voiceSamples
                )
            }
            .onDisappear { voiceSamples.finish() }
            .scrollDismissesKeyboard(.immediately)
            .dismissesKeyboardOnBackgroundTap()
            .navigationTitle(AppStrings.addDeckTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppStrings.cancelTitle) {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(AppStrings.saveTitle) {
                        suggestVoiceLanguage(for: name)
                        onSave(name, emoji, voiceLanguage, voiceID)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// Picks the voice language named in the deck's name, if the user hasn't
    /// chosen one. Follows the name, so removing the language from it also
    /// clears the suggestion.
    private func suggestVoiceLanguage(for deckName: String) {
        guard !hasChosenVoiceLanguage else { return }
        voiceLanguage = VoiceLanguageDetector.language(in: deckName)
        voiceID = nil
    }
}

/// An icon button that switches its symbol to the filled variant while pressed,
/// as iOS icon buttons do. `.borderless` gives a list-row button no visible press state.
private struct FilledWhenPressedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .symbolVariant(configuration.isPressed ? .fill : .none)
            .foregroundStyle(.tint)
            // Enlarges the tap target without taking layout space.
            .padding(8)
            .contentShape(.rect)
            .padding(-8)
    }
}

#Preview {
    NavigationStack {
        DecksView()
            .environment(AppNavigation())
    }
    .modelContainer(LexiModelContainer.preview)
}
