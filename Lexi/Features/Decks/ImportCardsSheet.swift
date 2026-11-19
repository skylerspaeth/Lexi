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
/// to a deck. It only ever adds: nothing in the deck is changed or replaced, and the sheet says so.
struct ImportCardsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let entries: [NewCardEntry]
    let decks: [Deck]
    let onConfirm: (_ selected: [NewCardEntry], _ deck: Deck) -> Void

    /// Indices into `entries`; every card starts selected.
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
        _selected = State(initialValue: Set(entries.indices))
        _pickedDeckID = State(initialValue: defaultDeck?.id ?? decks.first?.id)
    }

    private var deck: Deck? {
        decks.first { $0.id == pickedDeckID }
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
            List {
                Section {
                    Picker(AppStrings.importCardsDeckTitle, selection: $pickedDeckID) {
                        ForEach(decks) { deck in
                            Text("\(deck.emoji) \(deck.name)").tag(Optional(deck.id))
                        }
                    }
                } footer: {
                    if let deck {
                        Text(AppStrings.cardCountFooter(LexiDataService.activeCards(in: deck.cards ?? [], for: deck).count))
                    }
                }

                Section {
                    Text(additiveCaption)
                        .font(.subheadline)
                }

                Section {
                    ForEach(shownIndices, id: \.self) { index in
                        row(for: index)
                    }
                }
            }
            .searchable(text: $searchText, prompt: AppStrings.searchCardsPrompt)
            .navigationTitle(AppStrings.importCardsTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppStrings.cancelTitle) {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button(selected.count == entries.count ? AppStrings.deselectAllTitle : AppStrings.selectAllTitle) {
                        selected = selected.count == entries.count ? [] : Set(entries.indices)
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(AppStrings.importCardsAddTitle(selected.count)) {
                        if let deck {
                            onConfirm(selected.sorted().map { entries[$0] }, deck)
                        }
                        dismiss()
                    }
                    .disabled(selected.isEmpty || deck == nil)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var additiveCaption: String {
        guard let deck, !selected.isEmpty else { return AppStrings.importCardsNoneSelected }
        return AppStrings.importCardsCaption(count: selected.count, deckName: deck.name)
    }

    private func row(for index: Int) -> some View {
        let isSelected = selected.contains(index)
        return Button {
            if isSelected {
                selected.remove(index)
            } else {
                selected.insert(index)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)

                CardRowView(
                    frontText: entries[index].frontText,
                    backText: entries[index].backText,
                    highlightWords: searchWords
                )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
