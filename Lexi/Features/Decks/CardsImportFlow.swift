//
//  CardsImportFlow.swift
//  Lexi
//

import SwiftData
import SwiftUI

/// Everything about importing a `.lexicards`: the file picker (which only offers `.lexicards`), reading the file, the Add Cards
/// sheet, and its error alert. `openedURL` is for a file the system opened in Lexi (AirDrop, Files); it is read once and cleared.
private struct CardsImportFlow: ViewModifier {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppNavigation.self) private var navigation
    @Query private var decks: [Deck]
    @Query private var settings: [AppSettings]
    @Binding var isPicking: Bool
    @Binding var openedURL: URL?
    /// The deck the sheet starts on; the active deck when nil.
    let defaultDeck: Deck?
    @State private var state: ImportCardsState?
    @State private var errorMessage: String?
    @State private var didImport = false

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPicking, allowedContentTypes: [.lexiCards]) { result in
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
                ImportCardsSheet(
                    entries: state.entries,
                    decks: decks.filter { $0.deletedAt == nil }.sorted { $0.createdAt < $1.createdAt },
                    defaultDeck: defaultDeck ?? LexiDataService.activeDeck(from: decks, settings: settings)
                ) { selected, deck in
                    do {
                        try DeckImportService.importCards(selected, into: deck, in: modelContext)
                        didImport = true
                    } catch {
                        errorMessage = error.localizedDescription
                    }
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
            let document = try DeckImportService.decodeCards(try DeckArchive.contents(of: url))
            try DeckImportService.validateCards(document)
            state = ImportCardsState(entries: document.cards)
        } catch let error as DeckImportError {
            errorMessage = AppStrings.importErrorMessage(for: error)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension View {
    func cardsImportFlow(isPicking: Binding<Bool>, openedURL: Binding<URL?> = .constant(nil), defaultDeck: Deck? = nil) -> some View {
        modifier(CardsImportFlow(isPicking: isPicking, openedURL: openedURL, defaultDeck: defaultDeck))
    }
}

/// The system copies a file opened in Lexi into the app's Inbox; once its bytes are read, the copy is no longer needed.
func discardInboxCopy(of url: URL) {
    if url.path.hasPrefix(URL.documentsDirectory.appending(path: "Inbox").path) {
        try? FileManager.default.removeItem(at: url)
    }
}
