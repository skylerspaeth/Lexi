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

    @State private var includeProgress = true
    @State private var shareURL: URL?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(AppStrings.includeProgressDataTitle, isOn: $includeProgress)
                } footer: {
                    Text(AppStrings.includeProgressDataFooter)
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
            .task(id: includeProgress) {
                prepareShareFile()
            }
            .alert(AppStrings.exportErrorTitle, isPresented: isShowingError, presenting: errorMessage) { _ in
                Button(AppStrings.cancelTitle, role: .cancel) {}
            } message: { message in
                Text(message)
            }
        }
        .presentationDetents([.medium])
    }

    /// Writes the archive to a temp file eagerly so `ShareLink` has an item ready the
    /// moment the user taps it — `ShareLink` needs its `item` up front, it can't build
    /// one lazily on tap the way `.fileExporter`'s callback could.
    private func prepareShareFile() {
        do {
            let document = try DeckExportService.buildDocument(
                for: state.deck,
                includeProgress: includeProgress,
                in: modelContext
            )
            let data = try DeckArchive.makeZipData(for: document)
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
