//
//  ImportDeckSheet.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/11/26.
//

import SwiftUI

struct ImportDeckState: Identifiable {
    let id = UUID()
    var document: LexiDeckExportDocument
    var exportedDeck: ExportedDeck

    init(document: LexiDeckExportDocument) {
        self.document = document
        self.exportedDeck = document.decks[0]
    }
}

struct ImportDeckSheet: View {
    @Environment(\.dismiss) private var dismiss
    let state: ImportDeckState
    let onConfirm: (_ name: String, _ emoji: String, _ includeProgress: Bool) -> Void

    @State private var includeProgress: Bool
    @State private var name: String
    @State private var emoji: String

    /// Whether the archive actually has progress data to offer — when it
    /// doesn't, the toggle is shown disabled and locked off rather than
    /// hidden, so it's clear what wasn't included at export.
    private var canImportProgress: Bool { state.document.includesProgress }

    init(
        state: ImportDeckState,
        onConfirm: @escaping (_ name: String, _ emoji: String, _ includeProgress: Bool) -> Void
    ) {
        self.state = state
        self.onConfirm = onConfirm
        _includeProgress = State(initialValue: state.document.includesProgress)
        _name = State(initialValue: state.exportedDeck.name)
        _emoji = State(initialValue: state.exportedDeck.emoji)
    }

    var body: some View {
        NavigationStack {
            List {
                Section(AppStrings.importAsSectionTitle) {
                    DeckNameAndIconField(name: $name, emoji: $emoji)
                }

                Section {
                    Toggle(AppStrings.includeProgressDataTitle, isOn: $includeProgress)
                        .disabled(!canImportProgress)
                } footer: {
                    Text(AppStrings.includeProgressDataFooter)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .dismissesKeyboardOnBackgroundTap()
            .navigationTitle(AppStrings.importDeckTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppStrings.cancelTitle) {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(AppStrings.importActionTitle) {
                        onConfirm(name, emoji, includeProgress)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
