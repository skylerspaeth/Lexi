//
//  ExportDeckSheet.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/11/26.
//

import SwiftData
import SwiftUI

struct ExportDeckState: Identifiable {
    let id = UUID()
    var deck: Deck
}

struct ExportDeckSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let state: ExportDeckState
    @Query private var assets: [CardAsset]

    @State private var includeProgress = true
    @State private var includeAudio = true
    @State private var shareURL: URL?
    @State private var errorMessage: String?

    private struct ExportOptions: Equatable {
        var includeProgress: Bool
        var includeAudio: Bool
    }

    init(state: ExportDeckState) {
        self.state = state
        let deckID = state.deck.id
        _assets = Query(filter: #Predicate<CardAsset> { $0.deckID == deckID && $0.deletedAt == nil })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(AppStrings.includeProgressDataTitle, isOn: $includeProgress)
                        .tint(.accentColor)
                } footer: {
                    Text(AppStrings.includeProgressDataFooter)
                }

                Section {
                    if deckHasAudio {
                        Toggle(AppStrings.includeAudioTitle, isOn: $includeAudio)
                            .tint(.accentColor)
                    } else {
                        Text(AppStrings.exportNoAudio)
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    if deckHasAudio {
                        Text(AppStrings.includeAudioFooter)
                    }
                }
            }
            .contentMargins(.top, 0, for: .scrollContent)
            .navigationTitle(AppStrings.exportDeckTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppStrings.cancelTitle) {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    if let shareURL {
                        ShareLink(item: shareURL) {
                            Text(AppStrings.exportActionTitle)
                        }
                    } else {
                        ProgressView()
                    }
                }
            }
            .task(id: ExportOptions(includeProgress: includeProgress, includeAudio: includeAudio)) {
                await prepareShareFile()
            }
            .alert(AppStrings.exportErrorTitle, isPresented: isShowingError, presenting: errorMessage) { _ in
                Button(AppStrings.cancelTitle, role: .cancel) {}
            } message: { message in
                Text(message)
            }
        }
        .presentationDetents([.medium])
    }

    private var deckHasAudio: Bool {
        assets.contains { $0.kind == .audio && $0.data != nil }
    }

    /// Writes the archive to a temp file eagerly so `ShareLink` has an item ready the
    /// moment the user taps it — `ShareLink` needs its `item` up front, it can't build
    /// one lazily on tap the way `.fileExporter`'s callback could. Building the bundle
    /// itself stays on the main actor (it needs `modelContext`); only the zip encoding —
    /// the part that actually gets slower with audio in the deck — runs off of it.
    private func prepareShareFile() async {
        shareURL = nil
        do {
            let bundle = try DeckExportService.buildDocument(
                for: state.deck,
                includeProgress: includeProgress,
                includeAudio: includeAudio,
                in: modelContext
            )
            let data = try await DeckArchive.makeZipData(for: bundle)
            let fileName = DeckExportService.suggestedFileName(for: state.deck) + ".lexideck"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            try? FileManager.default.removeItem(at: url)
            try data.write(to: url, options: .atomic)
            shareURL = url
        } catch {
            shareURL = nil
            errorMessage = error.localizedDescription
        }
    }

    private var isShowingError: Binding<Bool> {
        Binding {
            errorMessage != nil
        } set: { isShowing in
            if !isShowing {
                errorMessage = nil
            }
        }
    }
}
