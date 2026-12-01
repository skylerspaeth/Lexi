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
    let onConfirm: (
        _ name: String, _ emoji: String, _ includeProgress: Bool, _ includeAudio: Bool, _ includeVoice: Bool, _ newCardsPerDay: Int
    ) -> Void

    @State private var newCardsPerDay = Deck.defaultNewCardsPerDay
    @State private var includeProgress: Bool
    @State private var includeAudio: Bool
    @State private var includeVoice = true
    @State private var name: String
    @State private var emoji: String

    /// Whether the file has anything to pull in. Where it doesn't, a line says
    /// so in the switch's place.
    private let canImportProgress: Bool
    private let canImportAudio: Bool

    init(
        state: ImportDeckState,
        onConfirm: @escaping (
            _ name: String, _ emoji: String, _ includeProgress: Bool, _ includeAudio: Bool, _ includeVoice: Bool,
            _ newCardsPerDay: Int
        ) -> Void
    ) {
        self.state = state
        self.onConfirm = onConfirm
        let cards = state.exportedDeck.cards
        // A deck exported with its progress may never have been practiced.
        canImportProgress = state.document.includesProgress && cards.contains { !$0.reviewEvents.isEmpty }
        canImportAudio = cards.contains { $0.assets.contains { $0.kind == .audio } }
        _includeProgress = State(initialValue: canImportProgress)
        _includeAudio = State(initialValue: canImportAudio)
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
                    if canImportProgress {
                        Toggle(AppStrings.pullInProgressDataTitle, isOn: $includeProgress)
                            .tint(.accentColor)
                    } else {
                        Text(AppStrings.importNoProgress)
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    if canImportProgress {
                        Text(AppStrings.pullInProgressDataFooter)
                    }
                }

                Section {
                    if canImportAudio {
                        Toggle(AppStrings.pullInAudioTitle, isOn: $includeAudio)
                            .tint(.accentColor)
                    } else {
                        Text(AppStrings.importNoAudio)
                            .foregroundStyle(.secondary)
                    }
                }

                // The way to turn down the voice the deck came with.
                if let voice = DeckImportService.supportedVoice(of: state.exportedDeck) {
                    Section {
                        Toggle(AppStrings.wizardAudioTitle, isOn: $includeVoice)
                            .tint(.accentColor)
                    } footer: {
                        // No voice rows here, so the note gives the download's size.
                        Text(AppStrings.importVoiceFooter(size: voice.downloadBytes.formatted(.byteCount(style: .file))))
                    }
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
                        onConfirm(name, emoji, includeProgress, includeAudio, includeVoice, newCardsPerDay)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
