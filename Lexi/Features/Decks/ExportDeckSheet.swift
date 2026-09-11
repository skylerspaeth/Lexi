//
//  ExportDeckSheet.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/11/26.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct LexiDeckFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.lexiDeck] }
    static var writableContentTypes: [UTType] { [.lexiDeck] }

    var document: LexiDeckExportDocument

    init(document: LexiDeckExportDocument) {
        self.document = document
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        document = try DeckArchive.readDocument(from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try DeckArchive.makeZipData(for: document))
    }
}

struct ExportDeckState: Identifiable {
    let id = UUID()
    var decks: [Deck]
    var selectedDeckID: UUID?
}

struct ExportDeckSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let state: ExportDeckState

    @State private var selectedDeckID: UUID?
    @State private var includeProgress = true
    @State private var exportDocument: LexiDeckFileDocument?
    @State private var isExporting = false
    @State private var errorMessage: String?

    init(state: ExportDeckState) {
        self.state = state
        _selectedDeckID = State(initialValue: state.selectedDeckID ?? state.decks.first?.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                if state.decks.count > 1 {
                    Section {
                        Picker(AppStrings.exportDeckPickerTitle, selection: $selectedDeckID) {
                            ForEach(state.decks) { deck in
                                Text("\(deck.emoji) \(deck.name)").tag(Optional(deck.id))
                            }
                        }
                    }
                }

                Section {
                    Toggle(AppStrings.includeProgressDataTitle, isOn: $includeProgress)
                }
            }
            .navigationTitle(AppStrings.exportDeckTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppStrings.cancelTitle) {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(AppStrings.exportActionTitle) {
                        beginExport()
                    }
                    .disabled(selectedDeck == nil)
                }
            }
            .fileExporter(
                isPresented: $isExporting,
                document: exportDocument,
                contentType: .lexiDeck,
                defaultFilename: selectedDeck.map { DeckExportService.suggestedFileName(for: $0) }
            ) { result in
                switch result {
                case .success:
                    dismiss()
                case .failure(let error):
                    errorMessage = error.localizedDescription
                }
            }
            .alert(AppStrings.exportErrorTitle, isPresented: isShowingError, presenting: errorMessage) { _ in
                Button(AppStrings.cancelTitle, role: .cancel) {}
            } message: { message in
                Text(message)
            }
        }
        .presentationDetents([.medium])
    }

    private var selectedDeck: Deck? {
        state.decks.first { $0.id == selectedDeckID } ?? state.decks.first
    }

    private func beginExport() {
        guard let deck = selectedDeck else { return }
        do {
            let document = try DeckExportService.buildDocument(for: deck, includeProgress: includeProgress, in: modelContext)
            exportDocument = LexiDeckFileDocument(document: document)
            isExporting = true
        } catch {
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
