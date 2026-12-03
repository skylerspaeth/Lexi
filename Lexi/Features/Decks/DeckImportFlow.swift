//
//  DeckImportFlow.swift
//  Lexi
//

import SwiftData
import SwiftUI

/// Everything about importing a `.lexideck`: the file picker (which only offers `.lexideck`), reading the file, the import sheet, and
/// its error alert. `openedURL` is for a file the system opened in Lexi (AirDrop, Files); it is read once and cleared.
private struct DeckImportFlow: ViewModifier {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppNavigation.self) private var navigation
    @Binding var isPicking: Bool
    @Binding var openedURL: URL?
    let onImport: () -> Void
    @State private var state: ImportDeckState?
    @State private var errorMessage: String?
    @State private var didImport = false

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPicking, allowedContentTypes: [.lexiDeck]) { result in
                switch result {
                case .success(let url): load(url)
                case .failure(let error): errorMessage = error.localizedDescription
                }
            }
            .onChange(of: openedURL, initial: true) { _, url in
                guard let url else { return }
                openedURL = nil
                load(url)
                discardInboxCopy(of: url)
            }
            .sheet(item: $state, onDismiss: {
                // The toast waits for the sheet to be gone, so it isn't hidden behind it.
                if didImport {
                    didImport = false
                    navigation.isShowingImportToast = true
                }
            }) { state in
                ImportDeckSheet(state: state) { name, emoji, includeProgress, includeAudio, includeVoice, newCardsPerDay in
                    confirmImport(
                        state: state, name: name, emoji: emoji, includeProgress: includeProgress,
                        includeAudio: includeAudio, includeVoice: includeVoice, newCardsPerDay: newCardsPerDay
                    )
                }
            }
            .alert(
                AppStrings.importErrorTitle,
                isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
                presenting: errorMessage
            ) { _ in
                Button(AppStrings.cancelTitle, role: .cancel) {}
            } message: { message in
                Text(message)
            }
    }

    private func load(_ url: URL) {
        let didStartAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let data = try DeckArchive.contents(of: url)
            let document = try DeckImportService.decode(data)
            try DeckImportService.validate(document, archiveData: data)
            state = ImportDeckState(document: document, archiveData: data)
        } catch let error as DeckImportError {
            errorMessage = AppStrings.importErrorMessage(for: error)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func confirmImport(
        state: ImportDeckState, name: String, emoji: String, includeProgress: Bool, includeAudio: Bool,
        includeVoice: Bool, newCardsPerDay: Int
    ) {
        do {
            try DeckImportService.importDeck(
                from: state.exportedDeck,
                name: name,
                emoji: emoji,
                includeProgress: includeProgress,
                includeAudio: includeAudio,
                includeVoice: includeVoice,
                archiveData: state.archiveData,
                newCardsPerDay: newCardsPerDay,
                in: modelContext
            )
            didImport = true
            onImport()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension View {
    /// `onImport` runs as soon as a deck has been added.
    func deckImportFlow(
        isPicking: Binding<Bool>, openedURL: Binding<URL?> = .constant(nil), onImport: @escaping () -> Void = {}
    ) -> some View {
        modifier(DeckImportFlow(isPicking: isPicking, openedURL: openedURL, onImport: onImport))
    }
}
