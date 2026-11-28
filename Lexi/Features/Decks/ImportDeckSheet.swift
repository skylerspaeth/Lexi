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
    /// The whole archive's bytes (`DeckArchive.contents`, so mapped rather
    /// than loaded), retained so audio entries can be read at confirm time —
    /// the security-scoped URL `.fileImporter` handed us has closed by then,
    /// and only the manifest was ever decoded up front.
    var archiveData: Data

    init(document: LexiDeckExportDocument, archiveData: Data) {
        self.document = document
        self.exportedDeck = document.decks[0]
        self.archiveData = archiveData
    }
}

struct ImportDeckSheet: View {
    @Environment(\.dismiss) private var dismiss
    let state: ImportDeckState
    let onConfirm: (_ name: String, _ emoji: String, _ includeProgress: Bool, _ includeAudio: Bool, _ newCardsPerDay: Int) -> Void

    @State private var newCardsPerDay = Deck.defaultNewCardsPerDay
    @State private var includeProgress: Bool
    @State private var includeAudio: Bool
    @State private var name: String
    @State private var emoji: String

    /// Whether the archive actually has progress data to offer — when it
    /// doesn't, the toggle is shown disabled and locked off rather than
    /// hidden, so it's clear what wasn't included at export.
    private var canImportProgress: Bool { state.document.includesProgress }

    private var canImportAudio: Bool {
        state.exportedDeck.cards.contains { $0.assets.contains { $0.kind == .audio } }
    }

    init(
        state: ImportDeckState,
        onConfirm: @escaping (_ name: String, _ emoji: String, _ includeProgress: Bool, _ includeAudio: Bool, _ newCardsPerDay: Int) -> Void
    ) {
        self.state = state
        self.onConfirm = onConfirm
        _includeProgress = State(initialValue: state.document.includesProgress)
        _includeAudio = State(initialValue: state.exportedDeck.cards.contains { $0.assets.contains { $0.kind == .audio } })
        _name = State(initialValue: state.exportedDeck.name)
        _emoji = State(initialValue: state.exportedDeck.emoji)
    }

    var body: some View {
        NavigationStack {
            List {
                Section(AppStrings.importAsSectionTitle) {
                    DeckNameAndIconField(name: $name, emoji: $emoji)
                }

                NewCardsPerDaySection(count: $newCardsPerDay)

                Section {
                    Toggle(AppStrings.pullInProgressDataTitle, isOn: $includeProgress)
                        .disabled(!canImportProgress)
                } footer: {
                    Text(AppStrings.pullInProgressDataFooter)
                }

                Section {
                    Toggle(AppStrings.pullInAudioTitle, isOn: $includeAudio)
                        .disabled(!canImportAudio)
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
                        onConfirm(name, emoji, includeProgress, includeAudio, newCardsPerDay)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
