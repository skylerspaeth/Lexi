//
//  DecksView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftData
import SwiftUI

struct DecksView: View {
    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]
    @Environment(\.modelContext) private var modelContext
    @State private var editor: DeckEditorState?

    var body: some View {
        List {
            ForEach(availableDecks) { deck in
                Button {
                    try? LexiDataService.setActiveDeck(deck, in: modelContext)
                } label: {
                    HStack(spacing: 12) {
                        Text(deck.emoji)
                            .font(.title2)

                        Text(deck.name)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)

                        Spacer()

                        if activeDeck?.id == deck.id {
                            Image(systemName: "checkmark")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        editor = .rename(deck)
                    } label: {
                        Label(AppStrings.renameDeckTitle, systemImage: "pencil")
                    }
                }
                .contextMenu {
                    Button {
                        editor = .rename(deck)
                    } label: {
                        Label(AppStrings.renameDeckTitle, systemImage: "pencil")
                    }
                }
            }

            if availableDecks.isEmpty {
                ContentUnavailableView(AppStrings.noDecksTitle, systemImage: "rectangle.stack.badge.plus")
            }
        }
        .navigationTitle(AppStrings.decksTitle)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editor = .add
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(AppStrings.addDeckAccessibility)
            }
        }
        .sheet(item: $editor) { editor in
            DeckEditorSheet(editor: editor) { name, emoji in
                save(editor: editor, name: name, emoji: emoji)
            }
        }
    }

    private var availableDecks: [Deck] {
        decks
            .filter { $0.deletedAt == nil }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private var activeDeck: Deck? {
        LexiDataService.activeDeck(from: decks, settings: settings)
    }

    private func save(editor: DeckEditorState, name: String, emoji: String) {
        do {
            if let deck = editor.deck {
                try LexiDataService.renameDeck(deck, name: name, emoji: emoji, in: modelContext)
            } else {
                try LexiDataService.createDeck(name: name, emoji: emoji, in: modelContext)
            }
        } catch {
        }
    }
}

private struct DeckEditorState: Identifiable {
    let id = UUID()
    var deck: Deck?
    var name: String
    var emoji: String

    static let add = DeckEditorState(deck: nil, name: "", emoji: "🌎")

    static func rename(_ deck: Deck) -> DeckEditorState {
        DeckEditorState(deck: deck, name: deck.name, emoji: deck.emoji)
    }

    var title: LocalizedStringKey {
        deck == nil ? AppStrings.addDeckTitle : AppStrings.renameDeckTitle
    }
}

private struct DeckEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var emoji: String
    let editor: DeckEditorState
    let onSave: (String, String) -> Void

    init(editor: DeckEditorState, onSave: @escaping (String, String) -> Void) {
        self.editor = editor
        self.onSave = onSave
        _name = State(initialValue: editor.name)
        _emoji = State(initialValue: editor.emoji)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(AppStrings.deckEmojiTitle, text: $emoji)
                    TextField(AppStrings.deckNameTitle, text: $name)
                }
            }
            .navigationTitle(editor.title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppStrings.cancelTitle) {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(AppStrings.saveTitle) {
                        onSave(name, emoji)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

#Preview {
    NavigationStack {
        DecksView()
    }
    .modelContainer(LexiModelContainer.preview)
}
