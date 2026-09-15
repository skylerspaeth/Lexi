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
    let onConfirm: (Bool) -> Void

    @State private var includeProgress: Bool

    /// Whether the archive actually has progress data to offer — when it
    /// doesn't, the toggle is shown disabled and locked off rather than
    /// hidden, so it's clear what wasn't included at export.
    private var canImportProgress: Bool { state.document.includesProgress }

    init(state: ImportDeckState, onConfirm: @escaping (Bool) -> Void) {
        self.state = state
        self.onConfirm = onConfirm
        _includeProgress = State(initialValue: state.document.includesProgress)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent(AppStrings.deckNameTitle) {
                        HStack(spacing: 6) {
                            Text(state.exportedDeck.emoji)
                            Text(state.exportedDeck.name)
                        }
                    }

                    LabeledContent(AppStrings.cardsTitle, value: "\(state.exportedDeck.cards.count)")
                }

                Section {
                    Toggle(AppStrings.includeProgressDataTitle, isOn: $includeProgress)
                        .disabled(!canImportProgress)
                } footer: {
                    Text(AppStrings.includeProgressDataFooter)
                }
            }
            .navigationTitle(AppStrings.importDeckTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppStrings.cancelTitle) {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(AppStrings.importActionTitle) {
                        onConfirm(includeProgress)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
