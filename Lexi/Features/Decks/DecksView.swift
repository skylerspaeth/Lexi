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
    @State private var editor: DeckEditorState?
    @State private var deckPendingDeletion: Deck?
    @State private var exportState: ExportDeckState?
    @State private var isImporting = false
    @State private var importState: ImportDeckState?
    @State private var importErrorMessage: String?

    var body: some View {
        List {
            ForEach(availableDecks) { deck in
                NavigationLink {
                    DeckCardsView(deck: deck)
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

                    Button(role: .destructive) {
                        deckPendingDeletion = deck
                    } label: {
                        Label(AppStrings.deleteDeckTitle, systemImage: "trash")
                    }
                }
                .contextMenu {
                    Button {
                        try? LexiDataService.setActiveDeck(deck, in: modelContext)
                    } label: {
                        Label(AppStrings.activeDeckTitle, systemImage: "checkmark.circle")
                    }

                    Button {
                        editor = .rename(deck)
                    } label: {
                        Label(AppStrings.renameDeckTitle, systemImage: "pencil")
                    }

                    Button(role: .destructive) {
                        deckPendingDeletion = deck
                    } label: {
                        Label(AppStrings.deleteDeckTitle, systemImage: "trash")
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
                    exportState = ExportDeckState(decks: availableDecks, selectedDeckID: activeDeck?.id)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel(AppStrings.exportDeckAccessibility)
                .disabled(availableDecks.isEmpty)
            }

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
        .sheet(item: $exportState) { state in
            ExportDeckSheet(state: state)
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.lexiDeck]) { result in
            handleImport(result)
        }
        .sheet(item: $importState) { state in
            ImportDeckSheet(state: state) { includeProgress in
                confirmImport(state: state, includeProgress: includeProgress)
            }
        }
        .alert(
            AppStrings.importErrorTitle,
            isPresented: isShowingImportError,
            presenting: importErrorMessage
        ) { _ in
            Button(AppStrings.cancelTitle, role: .cancel) {}
        } message: { message in
            Text(message)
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

    private var isShowingDeleteConfirmation: Binding<Bool> {
        Binding {
            deckPendingDeletion != nil
        } set: { isShowing in
            if !isShowing {
                deckPendingDeletion = nil
            }
        }
    }

    private func delete(_ deck: Deck) {
        do {
            try LexiDataService.deleteDeck(deck, in: modelContext)
        } catch {
        }
        deckPendingDeletion = nil
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let didStartAccessing = url.startAccessingSecurityScopedResource()
            defer {
                if didStartAccessing {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            do {
                let data = try Data(contentsOf: url)
                let document = try DeckImportService.decode(data)
                try DeckImportService.validate(document)
                importState = ImportDeckState(document: document)
            } catch let error as DeckImportError {
                importErrorMessage = AppStrings.importErrorMessage(for: error)
            } catch {
                importErrorMessage = error.localizedDescription
            }
        case .failure(let error):
            importErrorMessage = error.localizedDescription
        }
    }

    private func confirmImport(state: ImportDeckState, includeProgress: Bool) {
        do {
            try DeckImportService.importDeck(from: state.exportedDeck, includeProgress: includeProgress, in: modelContext)
        } catch {
            importErrorMessage = error.localizedDescription
        }
    }

    private var isShowingImportError: Binding<Bool> {
        Binding {
            importErrorMessage != nil
        } set: { isShowing in
            if !isShowing {
                importErrorMessage = nil
            }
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
