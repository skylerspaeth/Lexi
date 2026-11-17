//
//  HomeView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftData
import SwiftUI

struct HomeView: View {
    var deckPicker: DeckPickerController

    @Query private var decks: [Deck]
    @Query private var cards: [Card]
    @Query private var reviewStates: [ReviewState]
    @Query private var reviewEvents: [ReviewEvent]
    @Query private var settings: [AppSettings]
    @Environment(\.modelContext) private var modelContext
    @Environment(AppNavigation.self) private var navigation
    @State private var isEditingStats = false
    @State private var editedStatOrder: [HomeStatKind] = []
    @State private var isShowingAddStatSheet = false
    @State private var statsDestination: StatsDestination?
    @State private var showsAddStatPlaceholder = false
    /// The stat tile currently being touched, so its remove badge can hide
    /// before the tile lifts.
    @State private var pressedStatKind: HomeStatKind?
    @State private var statBadgeRestoreTask: Task<Void, Never>?    /// False while a pushed screen (Practice, Settings, ...) covers Home. Home
    /// stays alive underneath it, so without this its stat tiles would keep
    /// recomputing over every card and review event on the main thread, which
    /// on a large deck drops frames in whatever screen is on top.
    @State private var isOnScreen = true
    @State private var lastStatItems = StatItemsSnapshot()
    var body: some View {
        NavigationStack {
            content
            .navigationTitle(AppStrings.appName)
            .toolbarTitleDisplayMode(.large)
            .background(NavigationItemSubtitleConfigurator(subtitle: currentDeckDisplay.name))
            .toolbar {
                if isEditingStats {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            withAnimation {
                                isEditingStats = false
                            }
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .accessibilityLabel(AppStrings.cancelEditStatsAccessibility)
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button(AppStrings.saveEditStatsAccessibility, systemImage: "checkmark", role: .confirm) {
                            saveStatOrder()
                        }
                        .labelStyle(.iconOnly)
                    }
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        deckMenu
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            editedStatOrder = persistedStatOrder
                            withAnimation {
                                isEditingStats = true
                            }
                        } label: {
                            Image(systemName: "square.grid.2x2")
                        }
                        .accessibilityLabel(AppStrings.rearrangeStatsAccessibility)
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            statsDestination = StatsDestination()
                        } label: {
                            Image(systemName: "chart.bar.xaxis")
                        }
                        .accessibilityLabel(AppStrings.statsAccessibility)
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            SettingsView()
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel(AppStrings.settingsAccessibility)
                    }
                }
            }
            .manageDecksDestination(for: .home, navigation: navigation)
            .sheet(item: $statsDestination) { destination in
                NavigationStack {
                    StatsView(highlightedKind: destination.highlightedKind)
                }
            }
            .sheet(isPresented: $isShowingAddStatSheet) {
                AddStatTileSheet(availableItems: availableStatItems(now: .now)) { kind in
                    addToEdit(kind)
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                deckSummary

                Button {
                    navigation.selectedTab = .add
                } label: {
                    HomeActionButton(
                        title: AppStrings.addWordTitle,
                        systemImage: "rectangle.stack.badge.plus",
                        tint: .blue,
                        iconSize: 22
                    )
                }
                .buttonStyle(.plain)
                .disabled(isEditingStats)
                .opacity(isEditingStats ? 0.4 : 1)

                NavigationLink {
                    PracticeView()
                } label: {
                    HomeActionButton(
                        title: AppStrings.practiceTitle,
                        systemImage: "play.fill",
                        tint: .green
                    )
                }
                .buttonStyle(.plain)
                .disabled(isEditingStats)
                .opacity(isEditingStats ? 0.4 : 1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 3)
            .padding(.bottom, 20)
            .contentShape(Rectangle())
        }
        // Toggling `isEditingStats` is wrapped in `withAnimation` so the
        // toolbar buttons morph into each other, but that same transaction
        // would also animate everything below (tile/badge swaps, the "add
        // stat" placeholder, the Add Card/Practice rows sliding down). Keep
        // the content snapping; the toolbar lives outside this subtree.
        // Add/remove-a-tile animations don't flip `isEditingStats`, so they
        // are unaffected.
        .transaction(value: isEditingStats) { $0.animation = nil }
        // The "add stat" placeholder is the one thing that should animate on
        // entering/leaving edit mode, but the transaction above strips the
        // animation from anything changed alongside `isEditingStats`. So its
        // visibility is its own state, flipped in a separate animated update.
        .onChange(of: wantsAddStatPlaceholder) { _, wants in
            withAnimation(.easeInOut(duration: 0.25)) {
                showsAddStatPlaceholder = wants
            }
        }
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
    }

    /// Reference type so a covered Home can hand back the tiles it last
    /// computed without mutating view state during `body`.
    private final class StatItemsSnapshot {
        var items: [HomeStatItem] = []
    }

    private func currentStatItems(now: Date) -> [HomeStatItem] {
        // Nobody can see the tiles while Home is covered, but a save from the
        // covering screen (rating a card) still re-evaluates this view, so
        // reuse the last result instead of recomputing. The first pass always
        // computes, and coming back on screen recomputes immediately.
        if !isOnScreen, !lastStatItems.items.isEmpty {
            return lastStatItems.items
        }

        let items = statItems(for: displayedStatOrder, now: now)
        lastStatItems.items = items
        return items
    }

    private var wantsAddStatPlaceholder: Bool {
        isEditingStats && editedStatOrder.count < HomeStatKind.maxVisibleCount
    }

    private var deckSummary: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let items = currentStatItems(now: timeline.date)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                ForEach(items, id: \.kind) { item in
                    // SwiftUI's reordering crashes ("Unexpected identifier
                    // type") when a reorderable row's top-level view is
                    // conditional content, which `statTile(for:)` is. A
                    // plain stack around it gives the row a fixed root.
                    VStack {
                        statTile(for: item)
                    }
                    .contentShape(.dragPreview, .rect(cornerRadius: 24))
                    .anchorPreference(key: StatTileBoundsKey.self, value: .bounds) { [item.kind: $0] }
                    .transition(.scale.combined(with: .opacity))
                }
                .reorderable()

                // The count check is repeated here, outside the animated
                // state, so the placeholder leaves in the same update as the
                // sixth tile arrives. Waiting for the separate update would
                // briefly lay out a seventh cell and a fourth row.
                if showsAddStatPlaceholder && editedStatOrder.count < HomeStatKind.maxVisibleCount {
                    addStatPlaceholder
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .reorderContainer(for: HomeStatItem.self, itemID: \.kind, isEnabled: isEditingStats, move: moveEditedStat)
            // The remove badges live in an overlay on the grid rather than on
            // each tile, so they hang off the tile corners without being part
            // of the tile's lifted drag preview (which would otherwise need
            // padding to fit them and show it as a square behind the tile).
            .overlayPreferenceValue(StatTileBoundsKey.self) { bounds in
                GeometryReader { proxy in
                    // Hides a tile's badge as soon as the tile is touched, so
                    // it doesn't slip behind the tile when it lifts. A press
                    // on the badge itself is ignored so the button still works.
                    Color.clear
                        .onTouchPhase { phase in
                            switch phase {
                            case .began(let point):
                                statBadgeRestoreTask?.cancel()
                                guard isEditingStats else {
                                    pressedStatKind = nil
                                    return
                                }
                                pressedStatKind = items.first { item in
                                    guard let anchor = bounds[item.kind] else { return false }
                                    let frame = proxy[anchor]
                                    let badgeCenter = CGPoint(x: frame.minX + 4, y: frame.minY + 4)
                                    return frame.contains(point)
                                        && hypot(point.x - badgeCenter.x, point.y - badgeCenter.y) > 22
                                }?.kind
                            case .ended:
                                NSLog("BADGEDBG ended")
                                pressedStatKind = nil
                            case .cancelled:
                                // The system cancels the touch when the tile
                                // lifts into a drag, with the finger still
                                // down. The badge stays hidden until the
                                // reorder lands or the next touch begins.
                                // SwiftUI reports neither the end of a drag
                                // nor a drop that changes nothing, so a
                                // timeout stops the badge staying hidden
                                // after the tile is put back where it was.
                                NSLog("BADGEDBG cancelled")
                                statBadgeRestoreTask?.cancel()
                                statBadgeRestoreTask = Task {
                                    try? await Task.sleep(for: .seconds(3))
                                    NSLog("BADGEDBG timer fired cancelled=\(Task.isCancelled)")
                                    guard !Task.isCancelled else { return }
                                    pressedStatKind = nil
                                }
                            }
                        }

                    if isEditingStats {
                        ForEach(items, id: \.kind) { item in
                            if let anchor = bounds[item.kind] {
                                // `.position` would make the badge fill the
                                // whole overlay, so a scale transition on it
                                // would scale about the grid's center and
                                // fly in from the top. A zero-size point,
                                // offset to the corner, with the badge
                                // centered on it keeps the transition on the
                                // badge itself.
                                Color.clear
                                    .frame(width: 0, height: 0)
                                    .overlay {
                                        removeBadge(for: item.kind)
                                            .opacity(pressedStatKind == item.kind ? 0 : 1)
                                            .transition(.scale.combined(with: .opacity))
                                    }
                                    .offset(x: proxy[anchor].minX + 4, y: proxy[anchor].minY + 4)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func statTile(for item: HomeStatItem) -> some View {
        let tile = StatTile(
            title: item.title,
            value: item.value,
            symbol: item.symbol,
            gradient: item.gradient,
            valueStyle: item.valueStyle
        )

        if isEditingStats {
            tile
        } else {
            switch item.route {
            case .practice:
                NavigationLink {
                    PracticeView()
                } label: {
                    tile
                }
                .buttonStyle(.plain)
            case .cardList(_, let filter):
                // Cards is a tab now rather than a page pushed from Home.
                Button {
                    navigation.showCards(filter: filter)
                } label: {
                    tile
                }
                .buttonStyle(.plain)
            case nil:
                // No action of its own: show where this number comes from.
                Button {
                    statsDestination = StatsDestination(highlightedKind: item.kind)
                } label: {
                    tile
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func removeBadge(for kind: HomeStatKind) -> some View {
        Button {
            removeFromEdit(kind)
        } label: {
            Image(systemName: "minus.circle.fill")
                .font(.title2)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .red)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(AppStrings.removeStatAccessibility)
    }

    private var addStatPlaceholder: some View {
        Button {
            isShowingAddStatSheet = true
        } label: {
            VStack(alignment: .leading, spacing: StatTile.labelGap) {
                Image(systemName: "plus")
                    .font(.system(size: 21, weight: .semibold))
                    .frame(width: StatTile.iconSlotSize, height: StatTile.iconSlotSize)

                Text(AppStrings.addStatAccessibility)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .padding(StatTile.contentSpacing)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6, 6]))
                    .foregroundStyle(Color.secondary.opacity(0.4))
            )
            .contentShape(.rect(cornerRadius: 24))
        }
        .buttonStyle(.plain)
    }

    /// Applies the system's reorder gesture to the stats being edited: the
    /// dragged tiles land before the tile they were dropped on, or at the end.
    private func moveEditedStat(_ difference: ReorderDifference<HomeStatKind, ReorderableSingleCollectionIdentifier>) {
        let moved = difference.sources.filter { editedStatOrder.contains($0) }
        var order = editedStatOrder.filter { !moved.contains($0) }
        switch difference.destination.position {
        case .before(let id):
            let index = order.firstIndex(of: id) ?? order.endIndex
            order.insert(contentsOf: moved, at: index)
        case .end:
            order.append(contentsOf: moved)
        }
        statBadgeRestoreTask?.cancel()
        pressedStatKind = nil
        withAnimation {
            editedStatOrder = order
        }
    }

    private func addToEdit(_ kind: HomeStatKind) {
        guard !editedStatOrder.contains(kind), editedStatOrder.count < HomeStatKind.maxVisibleCount else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            editedStatOrder.append(kind)
        }
    }

    private func removeFromEdit(_ kind: HomeStatKind) {
        withAnimation(.easeInOut(duration: 0.2)) {
            editedStatOrder.removeAll { $0 == kind }
        }
    }

    private func saveStatOrder() {
        try? LexiDataService.setHomeStatOrder(editedStatOrder.map(\.rawValue), in: modelContext)
        withAnimation {
            isEditingStats = false
        }
    }

    private var persistedStatOrder: [HomeStatKind] {
        guard let record = settings.sorted(by: { $0.createdAt < $1.createdAt }).first,
              record.hasCustomizedHomeStats else {
            return HomeStatKind.defaultOrder
        }
        return HomeStatKind.order(from: record.homeStatOrder)
    }

    private var displayedStatOrder: [HomeStatKind] {
        isEditingStats ? editedStatOrder : persistedStatOrder
    }

    private func availableStatItems(now: Date) -> [HomeStatItem] {
        statItems(for: HomeStatKind.allCases, now: now)
            .filter { !editedStatOrder.contains($0.kind) }
    }

    private func statItems(for order: [HomeStatKind], now: Date) -> [HomeStatItem] {
        let counts = practiceCounts(now: now)
        let deckStats = practiceStats
        // The Cards tab for the active deck, narrowed to the cards a stat counts.
        func cardListRoute(_ filterKind: CardFilterKind? = nil) -> HomeStatRoute? {
            activeDeck.map { .cardList(deckID: $0.id, filter: CardFilter(kind: filterKind)) }
        }

        return order.map { kind in
            switch kind {
            case .dueNow:
                HomeStatItem(kind: kind, value: counts.dueNow, route: .practice)
            case .laterToday:
                HomeStatItem(kind: kind, value: counts.dueLaterToday, route: cardListRoute(.laterToday))
            case .streak:
                HomeStatItem(kind: kind, value: currentStreak(now: now), route: nil)
            case .totalCards:
                HomeStatItem(kind: kind, value: activeCardCount, route: cardListRoute())
            case .cardsStudied:
                HomeStatItem(kind: kind, value: deckStats.cardsStudied, route: cardListRoute(.studied))
            case .newCards:
                HomeStatItem(kind: kind, value: deckStats.newCards, route: cardListRoute(.new))
            case .deckCompletion:
                HomeStatItem(kind: kind, value: deckStats.completionPercentage, route: cardListRoute())
            case .timeToday:
                HomeStatItem(kind: kind, value: timeSpentMinutes(.today, now: now), route: nil)
            case .timeWeek:
                HomeStatItem(kind: kind, value: timeSpentMinutes(.week, now: now), route: nil)
            case .timeAllTime:
                HomeStatItem(kind: kind, value: timeSpentMinutes(.allTime, now: now), route: nil)
            case .totalDecks:
                HomeStatItem(kind: kind, value: PracticeStatsService.totalDecks(decks: decks), route: nil)
            case .totalCardsAllDecks:
                HomeStatItem(
                    kind: kind,
                    value: PracticeStatsService.totalCardsAllDecks(cards: cards, decks: decks),
                    route: nil
                )
            case .totalReviews:
                HomeStatItem(kind: kind, value: reviewEvents.count, route: nil)
            case .timeAllDecks:
                HomeStatItem(
                    kind: kind,
                    value: PracticeStatsService.timeSpentMinutesAllDecks(reviewEvents: reviewEvents),
                    route: nil
                )
            }
        }
    }

    private var deckMenu: some View {
        DeckPickerButton(controller: deckPicker, currentDeck: currentDeckDisplay)
    }

    private var activeDeck: Deck? {
        LexiDataService.activeDeck(from: decks, settings: settings)
    }

    private var currentDeckDisplay: DeckDisplay {
        let deck = activeDeck
        guard let deck else {
            return .placeholder
        }

        return DeckDisplay(
            id: deck.id,
            emoji: deck.emoji,
            name: deck.name
        )
    }

    private var activeCardCount: Int {
        LexiDataService.activeCards(in: cards, for: activeDeck).count
    }

    private func practiceCounts(now: Date) -> PracticeCounts {
        PracticeQueueService.counts(
            cards: cards,
            reviewStates: reviewStates,
            deck: activeDeck,
            now: now
        )
    }

    private func currentStreak(now: Date) -> Int {
        StreakService.currentStreak(reviewEvents: reviewEvents, now: now)
    }

    private var practiceStats: DeckPracticeStats {
        PracticeStatsService.stats(cards: cards, reviewStates: reviewStates, deck: activeDeck)
    }

    private func timeSpentMinutes(_ range: PracticeTimeRange, now: Date) -> Int {
        PracticeStatsService.timeSpentMinutes(
            reviewEvents: reviewEvents,
            deck: activeDeck,
            range: range,
            now: now
        )
    }
}

#Preview {
    HomeView(deckPicker: DeckPickerController())
        .environment(AppNavigation())
        .modelContainer(LexiModelContainer.preview)
}

/// Collects each stat tile's frame so the remove badges can be positioned
/// over their corners from outside the reorderable rows.
private struct StatTileBoundsKey: PreferenceKey {
    static let defaultValue: [HomeStatKind: Anchor<CGRect>] = [:]

    static func reduce(value: inout [HomeStatKind: Anchor<CGRect>], nextValue: () -> [HomeStatKind: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}
