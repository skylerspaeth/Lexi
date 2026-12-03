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
    /// This deck's assets, narrowed in `init` (fetching every deck's was about 3.5 times slower, and loaded their audio too). Because
    /// that query is built in `init`, this view must not be created inside a `NavigationLink` destination: the stack re-runs the
    /// closure, the query never settles, and opening a card froze the app in a render loop (it did from Deck Settings). The Cards
    /// tab holds it as the stack's root, which is fine.
    @Query private var assets: [CardAsset]
    @Binding var filter: CardFilter
    @State private var searchText = ""
    @State private var sortMode: CardSortMode = .dateCreated
    @State private var isImportingCards = false
    /// `.active` while cards are being picked for deleting: rows then select instead of opening.
    @State private var editMode = EditMode.inactive
    @State private var selectedCardIDs: Set<UUID> = []
    @State private var isConfirmingDelete = false

    private var isSelecting: Bool { editMode.isEditing }

    /// The picked cards, including any a search or filter has since hidden. The confirmation counts these.
    private var selectedCards: [Card] {
        activeCards.filter { selectedCardIDs.contains($0.id) }
    }

    /// Nil outside selection mode, so a tap only opens the card.
    private var listSelection: Binding<Set<UUID>>? {
        isSelecting ? $selectedCardIDs : nil
    }

    init(deck: Deck, filter: Binding<CardFilter>) {
        self.deck = deck
        _filter = filter
        let deckID = deck.id
        _assets = Query(filter: #Predicate<CardAsset> { $0.deckID == deckID && $0.deletedAt == nil })
    }

    var body: some View {
        Group {
            if sortMode == .alphabetical {
                alphabeticalList
            } else {
                sortedList
            }
        }
        .environment(\.editMode, $editMode)
        // Over the list, not a row of it, which stretched it apart.
        .overlay {
            if filteredCards.isEmpty {
                if !searchWords.isEmpty {
                    ContentUnavailableView.search(text: searchText.trimmingCharacters(in: .whitespacesAndNewlines))
                } else {
                    ContentUnavailableView {
                        Label {
                            // The system's gap under the icon is a little wide.
                            Text(activeCards.isEmpty ? AppStrings.noCardsTitle : AppStrings.noMatchingCardsTitle)
                                .padding(.top, -8)
                        } icon: {
                            Image(systemName: "rectangle.stack.badge.minus")
                        }
                    }
                }
            }
        }
        // An empty list would otherwise be pulled down through the message,
        // title and search field passing behind it.
        .scrollDisabled(filteredCards.isEmpty)
        // Search sits under the title rather than in the bottom bar: this
        // list lives in a tab, where the bottom edge belongs to the tab bar.
        // Not `displayMode: .always`: on a cold launch the first switch to this
        // tab then left the large title collapsed with the list not scrolled.
        .searchable(text: $searchText, prompt: AppStrings.searchCardsPrompt)
        .navigationTitle(AppStrings.cardsTitle)
        .cardsImportFlow(isPicking: $isImportingCards, defaultDeck: deck)
        .toolbar {
            // Each state is its own item rather than one item whose content
            // changes: swapping a toolbar button's content in place sometimes
            // left an empty gap where the last button should be.
            if isSelecting {
                ToolbarItem(placement: .topBarTrailing) {
                    deleteSelectedButton
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isImportingCards = true
                    } label: {
                        Image(systemName: "tray.and.arrow.down")
                    }
                    .accessibilityLabel(AppStrings.importCardsAccessibility)
                }
            }

            if !isSelecting {
                ToolbarItem(placement: .topBarTrailing) {
                    viewOptionsMenu
                }
            }

            if isSelecting {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(AppStrings.cancelTitle, systemImage: "xmark") {
                        setSelecting(false)
                    }
                    .labelStyle(.iconOnly)
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(AppStrings.selectCardsTitle, systemImage: "checkmark.circle") {
                        setSelecting(true)
                    }
                    .labelStyle(.iconOnly)
                    .disabled(activeCards.isEmpty)
                }
            }
        }
    }

    private var deleteSelectedButton: some View {
        Button(AppStrings.deleteTitle, systemImage: "trash", role: .destructive) {
            isConfirmingDelete = true
        }
        .labelStyle(.iconOnly)
        .disabled(selectedCards.isEmpty)
        .confirmationDialog(
            AppStrings.deleteCardsConfirmationTitle(selectedCards.count),
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button(AppStrings.deleteTitle, role: .destructive) {
                try? LexiDataService.deleteCards(selectedCards, in: modelContext)
                setSelecting(false)
            }
            Button(AppStrings.cancelTitle, role: .cancel) {}
        } message: {
            Text(AppStrings.deleteCardsConfirmationMessage)
        }
    }

    private func setSelecting(_ selecting: Bool) {
        selectedCardIDs = []
        withAnimation {
            editMode = selecting ? .active : .inactive
        }
    }

    /// Sorting and filtering in one menu, to save room in the navigation bar.
    /// For the filter: whether cards must match the chosen condition or must
    /// not, then the condition itself; "All Cards" clears it.
    private var viewOptionsMenu: some View {
        // Toggles rather than pickers: a section's heading only shows above
        // plain items, as in the deck switcher.
        Menu {
            Section(AppStrings.sortTitle) {
                ForEach(CardSortMode.allCases) { mode in
                    Toggle(isOn: Binding(get: { sortMode == mode }, set: { _ in sortMode = mode })) {
                        Label(mode.title, systemImage: mode.systemImage)
                    }
                }
            }

            Section(AppStrings.filterTitle) {
                Toggle(isOn: Binding(get: { filter.kind == nil }, set: { _ in filter.kind = nil })) {
                    Label(AppStrings.filterAllCardsTitle, systemImage: "rectangle.stack")
                }
                ForEach(CardFilterKind.menuCases) { kind in
                    Toggle(isOn: Binding(get: { filter.kind == kind }, set: { _ in filter.kind = kind })) {
                        Label(kind.title, systemImage: kind.systemImage)
                    }
                }
            }

            Section(AppStrings.filterModeTitle) {
                Toggle(isOn: Binding(get: { filter.isActive && !filter.isExcluded }, set: { _ in filter.isExcluded = false })) {
                    Label(AppStrings.filterIncludeTitle, systemImage: "eye")
                }
                Toggle(isOn: Binding(get: { filter.isActive && filter.isExcluded }, set: { _ in filter.isExcluded = true })) {
                    Label(AppStrings.filterExcludeTitle, systemImage: "eye.slash")
                }
            }
            // With All Cards there is nothing to match, so the mode has no effect
            // and neither is checked, though the last choice is kept.
            .disabled(!filter.isActive)
        } label: {
            Image(systemName: filter.isActive
                ? "line.3.horizontal.decrease.circle.fill"
                : "line.3.horizontal.decrease.circle")
                .foregroundStyle(filter.isActive ? (filter.isExcluded ? Color.red : Color.blue) : Color.primary)
        }
        .accessibilityLabel(AppStrings.sortAndFilterTitle)
    }

    private var sortedList: some View {
        List(selection: listSelection) {
            ForEach(sortedCards) { card in
                cardRow(for: card)
            }

            totalCountRow
        }
        .contentMargins(.top, 4, for: .scrollContent)
    }

    /// The deck's whole card count, at the end of the list. It stays the
    /// deck's total while a search narrows the rows above it. With a filter
    /// on, it says how many of the deck's cards are showing instead.
    ///
    /// It is a row in a section of its own, with no background, so it sits
    /// below the rounded group of cards instead of squaring off its corners.
    /// The system's footer spacing left more room above it than below it, so
    /// the section spacing is zeroed and the padding is set explicitly. The
    /// list adds some space below its last row of its own, so the bottom
    /// padding is smaller than the top to make the two gaps look equal.
    @ViewBuilder
    private var totalCountRow: some View {
        // With no cards to show, "No Cards" says it all.
        if !filteredCards.isEmpty {
            Section {
                Text(filter.isActive
                    ? AppStrings.filteredCardCountFooter(showing: filteredCards.count, total: activeCards.count)
                    : AppStrings.cardCountFooter(activeCards.count))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .listSectionSpacing(0)
        }
    }

    private var alphabeticalList: some View {
        List(selection: listSelection) {
            ForEach(alphabeticalSections) { section in
                Section(section.letter) {
                    ForEach(section.cards) { card in
                        cardRow(for: card)
                    }
                }
                .sectionIndexLabel(section.letter)
            }

            totalCountRow
        }
        .listSectionIndexVisibility(.visible)
    }

    @ViewBuilder
    private func cardRow(for card: Card) -> some View {
        let row = CardRowView(
            frontText: card.frontText,
            backText: card.backText,
            debugMetrics: isDebugModeEnabled ? ReviewDebugMetricsService.metrics(for: reviewState(for: card)) : nil,
            highlightWords: searchWords
        )
        Group {
            if isSelecting {
                // Not a link while picking: the list disables links then, which dims every row.
                row
            } else {
                NavigationLink {
                    CardDetailView(
                        card: card,
                        reviewState: reviewState(for: card)
                    )
                } label: {
                    row
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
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
            .searchKey
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
    }

    /// The deck's cards after the filter, before the search.
    private var filterMatchedCards: [Card] {
        guard filter.isActive else { return activeCards }

        let mediaByCardID = assets.reduce(into: [UUID: Set<CardAssetKind>]()) { result, asset in
            // Not `data`: reading it would load every blob just to filter.
            result[asset.cardID, default: []].insert(asset.kind)
        }
        return filter.apply(
            to: activeCards,
            statesByCardID: PracticeQueueService.canonicalStatesByCardID(reviewStates, deckID: deck.id),
            mediaByCardID: mediaByCardID,
            dueNowCardIDs: filter.kind == .dueNow ? dueNowCardIDs : []
        )
    }

    /// What Practice would show now, which depends on today's new cards.
    private var dueNowCardIDs: Set<UUID> {
        guard let today = try? PracticeQueueService.today(for: deck, in: modelContext) else { return [] }
        let queue = PracticeQueueService.queue(
            cards: cards,
            reviewStates: reviewStates,
            reviewEvents: today.events,
            deck: deck,
            dayStartHour: today.dayStartHour
        )
        return Set(queue.map(\.cardID))
    }

    private var filteredCards: [Card] {
        let candidates = filterMatchedCards
        guard !searchWords.isEmpty else { return candidates }
        return candidates.filter { card in
            let haystacks = [card.frontText, card.backText ?? "", card.note].map(\.searchKey)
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

/// A card as one list row: the front, the back under it, and (in debug mode) its scheduling numbers. Takes plain
/// text, not a `Card`, so the same row shows cards that are not stored yet (the `.lexicards` import list).
struct CardRowView: View {
    let frontText: String
    let backText: String?
    /// The card's context line, shown under the back when there is one.
    var noteText: String?
    var debugMetrics: ReviewDebugMetrics?
    var highlightWords: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HighlightedText(frontText, highlighting: highlightWords)
                .font(.body.weight(.semibold))
                .lineLimit(2)

            HighlightedText(backText ?? AppStrings.localized("practice.noAnswer.title"), highlighting: highlightWords)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            if let noteText, !noteText.isEmpty {
                HighlightedText(noteText, highlighting: highlightWords)
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .lineLimit(2)
            }

            if let metrics = debugMetrics {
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

struct CardDetailView: View {
    let card: Card
    let reviewState: ReviewState?
    /// Set when presented modally (e.g. from Practice): opens straight into
    /// editing and dismisses itself after saving or cancelling.
    var isModal = false

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var settings: [AppSettings]
    @Query private var audioAssets: [CardAsset]
    @State private var isEditing: Bool
    @State private var frontText = ""
    @State private var backText = ""
    @State private var noteText = ""
    @State private var mediaDraft = CardMediaDraft()
    @State private var audioEditor = CardAudioEditor()

    private var isDebugModeEnabled: Bool {
        settings.sorted { $0.createdAt < $1.createdAt }.first?.isDebugModeEnabled ?? false
    }

    private var existingAudioAsset: CardAsset? {
        CardMediaService.activeAudio(among: audioAssets)
    }

    init(card: Card, reviewState: ReviewState?, isModal: Bool = false) {
        self.card = card
        self.reviewState = reviewState
        self.isModal = isModal
        _isEditing = State(initialValue: isModal)
        let cardID = card.id
        _audioAssets = Query(filter: #Predicate<CardAsset> { $0.cardID == cardID && $0.deletedAt == nil })
    }

    var body: some View {
        List {
            CardFieldSections(
                frontText: $frontText,
                backText: $backText,
                noteText: $noteText,
                isEditable: isEditing,
                onCommit: save
            )

            if isEditing || existingAudioAsset != nil {
                CardMediaSection(
                    draft: $mediaDraft,
                    hasExistingAudio: existingAudioAsset != nil,
                    existingAudioDuration: existingAudioAsset?.durationSeconds,
                    existingAudioIsGenerated: existingAudioAsset?.isGenerated ?? false,
                    isEditable: isEditing,
                    speechOptions: .cardFields(front: frontText, back: backText, note: noteText),
                    voice: card.deck?.voicePack,
                    voiceSpeed: card.deck?.voiceSpeed ?? 1,
                    loadExistingAudioData: { existingAudioAsset?.data },
                    editor: audioEditor
                )
            }

            if isDebugModeEnabled {
                // Dimmed rather than hidden while editing, like Home's rearrange mode.
                DebugMetricsSection(metrics: ReviewDebugMetricsService.metrics(for: reviewState))
                    .disabled(isEditing)
                    .opacity(isEditing ? 0.4 : 1)
            }
        }
        .cardAudioEditor(audioEditor, draft: $mediaDraft)
        .navigationTitle(isModal ? AppStrings.editCardTitle : AppStrings.cardInfoTitle)
        .navigationBarBackButtonHidden(isEditing)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            // Swapping whole item sets, with the state flip animated, is what
            // gives the glass morph between buttons — same as Home's rearrange mode.
            if isEditing {
                ToolbarItem(placement: .topBarLeading) {
                    Button(AppStrings.cancelTitle, systemImage: "xmark") {
                        showCard()
                        if isModal {
                            dismiss()
                        } else {
                            withAnimation {
                                isEditing = false
                            }
                        }
                    }
                    .labelStyle(.iconOnly)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button(AppStrings.saveTitle, systemImage: "checkmark", role: .confirm, action: save)
                        .labelStyle(.iconOnly)
                        .disabled(!canSave)
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(AppStrings.editTitle, systemImage: "pencil") {
                        withAnimation {
                            isEditing = true
                        }
                    }
                    .labelStyle(.iconOnly)
                }
            }
        }
        .onAppear(perform: showCard)
    }

    private var canSave: Bool {
        !frontText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func showCard() {
        frontText = card.frontText
        backText = card.backText ?? ""
        noteText = card.note
        discardStagedMedia()
    }

    /// Drops any staged (not-yet-saved) audio change and its temp file, if
    /// it has one. Called both when Cancel reverts to the saved card, and
    /// after a successful Save — by then the file has already been read
    /// into a `CardAsset`, so this is just returning to a clean "unchanged"
    /// draft rather than actually discarding anything.
    private func discardStagedMedia() {
        audioEditor.tearDown()
        if case .replaced(let clip) = mediaDraft.audio {
            try? FileManager.default.removeItem(at: clip.fileURL)
        }
        mediaDraft = CardMediaDraft()
    }

    private func save() {
        guard canSave else { return }

        do {
            try LexiDataService.updateCard(
                card,
                front: frontText,
                back: backText,
                note: noteText,
                media: mediaDraft,
                in: modelContext
            )
            showCard()
            if isModal {
                dismiss()
            } else {
                withAnimation {
                    isEditing = false
                }
            }
        } catch {
            // Stay in edit mode so the user's changes aren't lost.
        }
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
        CardListView(deck: Deck(name: "Spanish", emoji: "🇪🇸"), filter: .constant(CardFilter()))
    }
    .environment(AppNavigation())
    .modelContainer(LexiModelContainer.preview)
}
