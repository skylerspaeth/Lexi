//
//  CardListView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/12/26.
//

import SwiftData
import SwiftUI

private enum CardSortMode: String, CaseIterable, Identifiable {
    case dateCreated
    case lastPracticed
    case alphabetical

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .dateCreated: AppStrings.sortDateCreatedTitle
        case .lastPracticed: AppStrings.sortLastPracticedTitle
        case .alphabetical: AppStrings.sortAlphabeticalTitle
        }
    }

    var systemImage: String {
        switch self {
        case .dateCreated: "calendar"
        case .lastPracticed: "clock.arrow.circlepath"
        case .alphabetical: "textformat"
        }
    }
}

private struct AlphabetSection: Identifiable {
    let letter: String
    let cards: [Card]

    var id: String { letter }
}

struct CardListView: View {
    let deck: Deck

    @Environment(\.modelContext) private var modelContext
    @Query private var cards: [Card]
    @Query private var reviewStates: [ReviewState]
    @Query private var settings: [AppSettings]
    @State private var searchText = ""
    @State private var sortMode: CardSortMode = .dateCreated

    var body: some View {
        Group {
            if sortMode == .alphabetical {
                alphabeticalList
            } else {
                sortedList
            }
        }
        .searchable(text: $searchText, prompt: AppStrings.searchCardsPrompt)
        .navigationTitle(AppStrings.cardsTitle)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker(AppStrings.sortTitle, selection: $sortMode) {
                        ForEach(CardSortMode.allCases) { mode in
                            Label(mode.title, systemImage: mode.systemImage).tag(mode)
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down.circle")
                }
                .accessibilityLabel(AppStrings.sortTitle)
            }
        }
    }

    private var sortedList: some View {
        List {
            ForEach(sortedCards) { card in
                cardRow(for: card)
            }

            if sortedCards.isEmpty {
                ContentUnavailableView(AppStrings.noCardsTitle, systemImage: "rectangle.stack.badge.minus")
            }
        }
        .contentMargins(.top, 16, for: .scrollContent)
    }

    private var alphabeticalList: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .trailing) {
                List {
                    ForEach(alphabeticalSections) { section in
                        Section(section.letter) {
                            ForEach(section.cards) { card in
                                cardRow(for: card)
                            }
                        }
                        .id(section.letter)
                    }

                    if filteredCards.isEmpty {
                        ContentUnavailableView(AppStrings.noCardsTitle, systemImage: "rectangle.stack.badge.minus")
                    }
                }

                if !alphabeticalSections.isEmpty {
                    AlphabetIndexView(letters: alphabeticalSections.map(\.letter)) { letter in
                        proxy.scrollTo(letter, anchor: .top)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cardRow(for card: Card) -> some View {
        NavigationLink {
            CardDetailView(
                card: card,
                reviewState: reviewState(for: card),
                isDebugModeEnabled: isDebugModeEnabled
            )
        } label: {
            CardRowView(
                card: card,
                reviewState: reviewState(for: card),
                isDebugModeEnabled: isDebugModeEnabled,
                highlightWords: searchWords
            )
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                delete(card)
            } label: {
                Label(AppStrings.deleteCardTitle, systemImage: "trash")
            }
        }
        .contextMenu {
            Button(role: .destructive) {
                delete(card)
            } label: {
                Label(AppStrings.deleteCardTitle, systemImage: "trash")
            }
        }
    }

    private var activeCards: [Card] {
        LexiDataService.activeCards(in: cards, for: deck)
    }

    private var searchWords: [String] {
        searchText
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
    }

    private var filteredCards: [Card] {
        guard !searchWords.isEmpty else { return activeCards }
        return activeCards.filter { card in
            let haystacks = [card.frontText, card.backText ?? "", card.note].map { $0.lowercased() }
            return searchWords.contains { word in
                haystacks.contains { $0.contains(word) }
            }
        }
    }

    private var sortedCards: [Card] {
        switch sortMode {
        case .dateCreated:
            return filteredCards.sorted { $0.createdAt < $1.createdAt }
        case .lastPracticed:
            return filteredCards.sorted { lastPracticedDate(for: $0) > lastPracticedDate(for: $1) }
        case .alphabetical:
            return filteredCards.sorted { $0.frontText.localizedCaseInsensitiveCompare($1.frontText) == .orderedAscending }
        }
    }

    private var alphabeticalSections: [AlphabetSection] {
        let grouped = Dictionary(grouping: filteredCards) { card -> String in
            let firstCharacter = card.frontText.trimmingCharacters(in: .whitespacesAndNewlines).first
            guard let firstCharacter, firstCharacter.isLetter else { return "#" }
            return String(firstCharacter).uppercased()
        }
        return grouped.keys.sorted().map { letter in
            AlphabetSection(
                letter: letter,
                cards: grouped[letter, default: []].sorted {
                    $0.frontText.localizedCaseInsensitiveCompare($1.frontText) == .orderedAscending
                }
            )
        }
    }

    private func lastPracticedDate(for card: Card) -> Date {
        reviewState(for: card)?.lastReviewedAt ?? .distantPast
    }

    private var isDebugModeEnabled: Bool {
        settings.sorted { $0.createdAt < $1.createdAt }.first?.isDebugModeEnabled ?? false
    }

    private func reviewState(for card: Card) -> ReviewState? {
        reviewStates
            .filter { $0.cardID == card.id && $0.deletedAt == nil }
            .sorted { $0.updatedAt > $1.updatedAt }
            .first
    }

    private func delete(_ card: Card) {
        try? LexiDataService.deleteCard(card, in: modelContext)
    }
}

private struct AlphabetIndexView: View {
    let letters: [String]
    let onSelect: (String) -> Void

    var body: some View {
        GeometryReader { geometry in
            let rowHeight = geometry.size.height / CGFloat(max(letters.count, 1))

            VStack(spacing: 0) {
                ForEach(letters, id: \.self) { letter in
                    Text(letter)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let index = min(max(Int(value.location.y / rowHeight), 0), letters.count - 1)
                        onSelect(letters[index])
                    }
            )
        }
        .frame(width: 20)
        .padding(.vertical, 8)
    }
}

private struct CardRowView: View {
    let card: Card
    let reviewState: ReviewState?
    let isDebugModeEnabled: Bool
    var highlightWords: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HighlightedText(card.frontText, highlighting: highlightWords)
                .font(.body.weight(.semibold))
                .lineLimit(2)

            HighlightedText(card.backText ?? AppStrings.localized("practice.noAnswer.title"), highlighting: highlightWords)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            if isDebugModeEnabled {
                let metrics = ReviewDebugMetricsService.metrics(for: reviewState)
                HStack(spacing: 10) {
                    Text(metrics.phase.rawValue.capitalized)
                    Text(metrics.retrievabilityText)
                    Text("S \(formatted(metrics.stability))")
                    Text("D \(formatted(metrics.difficulty))")
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func formatted(_ value: Double?) -> String {
        guard let value else { return "--" }
        return value.formatted(.number.precision(.fractionLength(2)))
    }
}

private struct CardDetailView: View {
    let card: Card
    let reviewState: ReviewState?
    let isDebugModeEnabled: Bool

    var body: some View {
        List {
            Section(AppStrings.frontTextTitle) {
                Text(card.frontText)
            }

            Section(AppStrings.backTextTitle) {
                Text(card.backText ?? AppStrings.localized("practice.noAnswer.title"))
                    .foregroundStyle(card.backText == nil ? .secondary : .primary)
            }

            if isDebugModeEnabled {
                DebugMetricsSection(metrics: ReviewDebugMetricsService.metrics(for: reviewState))
            }
        }
        .navigationTitle(AppStrings.cardsTitle)
    }
}

private struct DebugMetricsSection: View {
    let metrics: ReviewDebugMetrics

    var body: some View {
        Section(AppStrings.debugTitle) {
            LabeledContent(AppStrings.fsrsPhaseTitle, value: metrics.phase.rawValue.capitalized)
            LabeledContent(AppStrings.fsrsDueTitle, value: formatted(metrics.dueAt))
            LabeledContent(AppStrings.fsrsScheduledDaysTitle, value: "\(metrics.scheduledDays)")
            LabeledContent(AppStrings.fsrsRepsTitle, value: "\(metrics.reps)")
            LabeledContent(AppStrings.fsrsLapsesTitle, value: "\(metrics.lapses)")
            LabeledContent(AppStrings.fsrsStabilityTitle, value: formatted(metrics.stability))
            LabeledContent(AppStrings.fsrsDifficultyTitle, value: formatted(metrics.difficulty))
            LabeledContent(AppStrings.fsrsRetrievabilityTitle, value: metrics.retrievabilityText)
        }
    }

    private func formatted(_ value: Date?) -> String {
        guard let value else { return "--" }
        return value.formatted(date: .abbreviated, time: .shortened)
    }

    private func formatted(_ value: Double?) -> String {
        guard let value else { return "--" }
        return value.formatted(.number.precision(.fractionLength(3)))
    }
}

#Preview {
    NavigationStack {
        CardListView(deck: Deck(name: "Spanish", emoji: "🇪🇸"))
    }
    .modelContainer(LexiModelContainer.preview)
}
