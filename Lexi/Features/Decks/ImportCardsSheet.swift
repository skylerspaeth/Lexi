//
//  ImportCardsSheet.swift
//  Lexi
//

import SwiftUI

struct ImportCardsState: Identifiable {
    let id = UUID()
    let entries: [NewCardEntry]
}

/// Lists the cards of a `.lexicards` file so the user can untick any they don't want, then adds the rest
/// to a deck. It only ever adds: nothing in the deck is changed or replaced, and the sheet says so. A card the
/// deck already has, word for word, is greyed out and can't be picked; one with only the same front is flagged.
struct ImportCardsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let entries: [NewCardEntry]
    let decks: [Deck]
    let onConfirm: (_ selected: [NewCardEntry], _ deck: Deck) -> Void

    /// Indices into `entries`; every card starts selected except ones the deck already has in some form.
    @State private var selected: Set<Int>
    @State private var pickedDeckID: UUID?
    @State private var searchText = ""

    init(
        entries: [NewCardEntry],
        decks: [Deck],
        defaultDeck: Deck?,
        onConfirm: @escaping (_ selected: [NewCardEntry], _ deck: Deck) -> Void
    ) {
        self.entries = entries
        self.decks = decks
        self.onConfirm = onConfirm
        let initialDeck = defaultDeck ?? decks.first
        let duplicates = initialDeck.map { DeckImportService.duplicates(of: entries, in: $0) } ?? []
        _selected = State(initialValue: Self.defaultSelection(entries.count, duplicates))
        _pickedDeckID = State(initialValue: initialDeck?.id)
    }

    private static func defaultSelection(_ count: Int, _ duplicates: [DeckImportService.CardDuplicate]) -> Set<Int> {
        Set((0..<count).filter { !duplicates.indices.contains($0) || duplicates[$0] == .none })
    }

    private var deck: Deck? {
        decks.first { $0.id == pickedDeckID }
    }

    /// One entry per card in the file, in order, against the chosen deck.
    private var duplicates: [DeckImportService.CardDuplicate] {
        deck.map { DeckImportService.duplicates(of: entries, in: $0) } ?? Array(repeating: .none, count: entries.count)
    }

    private var searchWords: [String] {
        searchText.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    private var shownIndices: [Int] {
        guard !searchWords.isEmpty else { return Array(entries.indices) }
        return entries.indices.filter { index in
            let entry = entries[index]
            let haystacks = [entry.frontText, entry.backText ?? "", entry.note ?? ""].map { $0.lowercased() }
            return searchWords.contains { word in haystacks.contains { $0.contains(word) } }
        }
    }

    var body: some View {
        NavigationStack {
            let duplicates = duplicates
            // The system's own multi-select list (edit mode), so the circles and their animation are the real ones.
            List(selection: $selected) {
                Section {
                    Picker(AppStrings.importCardsDeckTitle, selection: $pickedDeckID) {
                        ForEach(decks) { deck in
                            Text("\(deck.emoji) \(deck.name)").tag(Optional(deck.id))
                        }
                    }
                    LabeledContent(AppStrings.importCardsToAddTitle, value: "\(selected.count)")
                    LabeledContent(AppStrings.importCardsSkippedTitle, value: "\(entries.count - selected.count)")
                } footer: {
                    Text(AppStrings.importCardsUnchangedFooter)
                }

                Section {
                    ForEach(shownIndices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 4) {
                            CardRowView(
                                frontText: entries[index].frontText,
                                backText: entries[index].backText,
                                noteText: entries[index].note,
                                highlightWords: searchWords
                            )
                            if duplicates[index] == .sameFront {
                                // A fixed icon column and gap, so wrapping onto a second line never changes the spacing.
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .frame(width: 16)
                                    Text(AppStrings.importCardsSameFront)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .font(.footnote)
                                .foregroundStyle(.orange)
                            }
                        }
                        .opacity(duplicates[index].canImport ? 1 : 0.4)
                        // The system drops the selection circle from a row that can't be selected, which would slide its text left;
                        // this is that circle's column, so the text stays where the other rows' text is.
                        .padding(.leading, duplicates[index].canImport ? 0 : 40)
                        .selectionDisabled(!duplicates[index].canImport)
                    }
                } header: {
                    Text(AppStrings.importCardsSelectHeader)
                } footer: {
                    if duplicates.contains(.identical) {
                        Text(AppStrings.importCardsGreyedFooter)
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .onChange(of: pickedDeckID) {
                // What the new deck already has changes which cards are worth adding, so start over from the default.
                // `self.duplicates`, not the copy taken while this body was built: that one is for the deck being left.
                selected = Self.defaultSelection(entries.count, self.duplicates)
            }
            .searchable(text: $searchText, prompt: AppStrings.searchCardsPrompt)
            .navigationTitle(AppStrings.importCardsTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppStrings.cancelTitle, systemImage: "xmark") {
                        dismiss()
                    }
                    .labelStyle(.iconOnly)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(AppStrings.importActionTitle, systemImage: "checkmark", role: .confirm) {
                        if let deck {
                            onConfirm(selected.sorted().map { entries[$0] }, deck)
                        }
                        dismiss()
                    }
                    .labelStyle(.iconOnly)
                    .disabled(selected.isEmpty || deck == nil)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
