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
    @Environment(DeckImports.self) private var deckImports
    @Binding var isPicking: Bool
    @Binding var openedURL: URL?
    let onImport: () -> Void
    @State private var state: ImportDeckState?
    @State private var errorMessage: String?
    /// The import the user confirmed, started once the sheet is gone.
    @State private var confirmed: (() -> Void)?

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
                // So the toast at the end can't be hidden behind the sheet.
                confirmed?()
                confirmed = nil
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
        confirmed = { [modelContext, navigation, onImport] in
            deckImports.start(name: name, in: modelContext, onFinish: {
                navigation.isShowingImportToast = true
                onImport()
            }) { container, progress in
                try await DeckImportService.importDeckInBackground(
                    from: state.exportedDeck,
                    name: name,
                    emoji: emoji,
                    includeProgress: includeProgress,
                    includeAudio: includeAudio,
                    includeVoice: includeVoice,
                    archiveData: state.archiveData,
                    newCardsPerDay: newCardsPerDay,
                    into: container,
                    progress: progress
                )
            }
        }
    }
}

/// The decks being imported, each shown as a banner of its own (`DeckImportBanners`) until it is in, or until the user
/// dismisses its failure. It lives above every screen, so an import goes on wherever the user goes meanwhile.
@MainActor
@Observable
final class DeckImports {
    struct Job: Identifiable {
        let id = UUID()
        let name: String
        /// The share of cards done; at 1 the deck is being saved.
        var fraction = 0.0
        var error: String?
    }

    private(set) var jobs: [Job] = []

    /// Whether a deck is on its way in (a failed one waiting to be dismissed isn't).
    var isImporting: Bool { jobs.contains { $0.error == nil } }

    /// Runs `work` (given the store's container and a progress callback, it returns the saved deck's ID), then makes the
    /// deck the active one and calls `onFinish`.
    func start(
        name: String,
        in context: ModelContext,
        onFinish: @escaping () -> Void,
        work: @escaping (ModelContainer, @escaping @Sendable (Double) -> Void) async throws -> UUID
    ) {
        let job = Job(name: name)
        jobs.append(job)
        Task {
            do {
                let deckID = try await work(context.container) { fraction in
                    Task { @MainActor in self.update(job.id) { $0.fraction = fraction } }
                }
                // Fetched from the store, so it is found even before the main context has merged the save.
                if let deck = try context.fetch(FetchDescriptor<Deck>(predicate: #Predicate { $0.id == deckID })).first {
                    LexiDataService.activate(deck, in: try LexiDataService.settings(in: context))
                    try context.save()
                }
                jobs.removeAll { $0.id == job.id }
                onFinish()
            } catch let error as DeckImportError {
                update(job.id) { $0.error = AppStrings.importErrorMessage(for: error) }
            } catch {
                update(job.id) { $0.error = error.localizedDescription }
            }
        }
    }

    func dismiss(_ job: Job) {
        jobs.removeAll { $0.id == job.id }
    }

    private func update(_ id: UUID, _ change: (inout Job) -> Void) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        change(&jobs[index])
    }
}

/// A box for each deck being imported, with its progress, or why it failed and a button to dismiss that. Shown with the
/// voice download banners on Home, and on the deck wizard's first page, where there is no Home yet.
struct DeckImportBanners: View {
    @Environment(DeckImports.self) private var deckImports

    var body: some View {
        ForEach(deckImports.jobs) { job in
            Group {
                if let error = job.error {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(AppStrings.homeDeckImportFailed(job.name, error))
                            .font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button(AppStrings.homeVoiceDownloadDismiss) { deckImports.dismiss(job) }
                            .buttonStyle(.bordered)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            if job.fraction < 1 {
                                Text(AppStrings.homeDeckImportTitle(job.name))
                                Spacer()
                                Text(job.fraction, format: .percent.precision(.fractionLength(0)))
                                    .monospacedDigit()
                            } else {
                                Text(AppStrings.homeDeckImportSaving(job.name))
                            }
                        }
                        .font(.subheadline)
                        ProgressView(value: job.fraction)
                    }
                }
            }
            .padding(18)
            .glassEffect(.regular, in: .rect(cornerRadius: 24))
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
