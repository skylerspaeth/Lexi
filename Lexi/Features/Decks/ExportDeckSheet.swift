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
    var deck: Deck
}

struct ExportDeckSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let state: ExportDeckState

    @State private var includeProgress = true
    @State private var exportDocument: LexiDeckFileDocument?
    @State private var isExporting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(AppStrings.includeProgressDataTitle, isOn: $includeProgress)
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
                    Button(AppStrings.exportActionTitle) {
                        beginExport()
                    }
                }
            }
            .fileExporter(
                isPresented: $isExporting,
                document: exportDocument,
                contentType: .lexiDeck,
                defaultFilename: DeckExportService.suggestedFileName(for: state.deck)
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

    private func beginExport() {
        do {
            let document = try DeckExportService.buildDocument(for: state.deck, includeProgress: includeProgress, in: modelContext)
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
