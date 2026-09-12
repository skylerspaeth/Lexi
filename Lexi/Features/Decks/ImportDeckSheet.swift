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

    init(state: ImportDeckState, onConfirm: @escaping (Bool) -> Void) {
        self.state = state
        self.onConfirm = onConfirm
        _includeProgress = State(initialValue: state.document.includesProgress)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        Text(state.exportedDeck.emoji)
                            .font(.title2)
                        Text(state.exportedDeck.name)
                            .font(.body.weight(.medium))
                    }

                    LabeledContent(AppStrings.cardsTitle, value: "\(state.exportedDeck.cards.count)")
                }

                if state.document.includesProgress {
                    Section {
                        Toggle(AppStrings.includeProgressDataTitle, isOn: $includeProgress)
                    }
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
