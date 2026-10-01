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
    /// False while a pushed screen (Practice, Settings, ...) covers Home. Home
    /// stays alive underneath it, so without this its stat tiles would keep
    /// recomputing over every card and review event on the main thread, which
    /// on a large deck drops frames in whatever screen is on top.
    @State private var isOnScreen = true
    @State private var lastStatItems = StatItemsSnapshot()
    /// Matches the remove badge's `.title2` icon closely enough to size the
    /// lifted tile's drag-preview shape (see `statGridGap`), including at
    /// larger Dynamic Type sizes.
    @ScaledMetric(relativeTo: .title2) private var removeBadgeDiameter: CGFloat = 30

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

    /// The gap between stat tiles, and how far the remove badge hangs past
    /// a tile's top-left corner.
    private static let statGridGap: CGFloat = 8

    private var deckSummary: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let items = currentStatItems(now: timeline.date)

            // The lifted tile is clipped to its row's frame, which would
            // slice off the remove badge hanging past the tile's corner. So
            // each row is padded by the badge's overhang on every side —
            // symmetric, even though the badge only hangs off one corner —
            // and the grid's spacing and edge padding are adjusted to cancel
            // it out, leaving the tiles exactly where they'd be without it.
            // Padding only the top/leading side (matching where the badge
            // actually is) put each row's true center off-center within its
            // own frame, and the system scales a tile up around that frame's
            // center for its native press/lift affordance — so an
            // off-center frame made that affordance visibly shift the tile
            // and reveal a sliver of it past its own rounded corner.
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: -Self.statGridGap), GridItem(.flexible())],
                spacing: -Self.statGridGap
            ) {
                ForEach(items, id: \.kind) { item in
                    // SwiftUI's reordering crashes ("Unexpected identifier
                    // type") when a reorderable row's top-level view is
                    // conditional content, which `statTile(for:)` is. A
                    // plain stack around it gives the row a fixed root.
                    VStack {
                        statTile(for: item)
                    }
                    .padding(Self.statGridGap)
                    // Without this, the lifted tile's floating preview is a
                    // plain rectangle sized to this padded frame, so a sharp
                    // square corner shows past the tile's own rounded one
                    // wherever the padding was added to fit the badge. This
                    // traces the actual silhouette — tile plus badge bump —
                    // instead.
                    .contentShape(
                        .dragPreview,
                        StatTileDragPreviewShape(cornerRadius: 24, badgeDiameter: removeBadgeDiameter, badgeInset: Self.statGridGap)
                    )
                    .transition(.scale.combined(with: .opacity))
                }
                .reorderable()

                if isEditingStats && editedStatOrder.count < HomeStatKind.maxVisibleCount {
                    addStatPlaceholder
                        .padding(Self.statGridGap)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(-Self.statGridGap)
            .reorderContainer(for: HomeStatItem.self, itemID: \.kind, isEnabled: isEditingStats, move: moveEditedStat)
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
                .overlay(alignment: .topLeading) {
                    removeBadge(for: item.kind)
                }
        } else {
            switch item.route {
            case .practice:
                NavigationLink {
                    PracticeView()
                } label: {
                    tile
                }
                .buttonStyle(.plain)
            case .cardList:
                // Cards is a tab now rather than a page pushed from Home.
                Button {
                    navigation.selectedTab = .cards
                } label: {
                    tile
                }
                .buttonStyle(.plain)
            case nil:
                tile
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
        .offset(x: -8, y: -8)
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
        let cardListRoute = activeDeck.map { HomeStatRoute.cardList(deckID: $0.id) }

        return order.map { kind in
            switch kind {
            case .dueNow:
                HomeStatItem(kind: kind, value: counts.dueNow, route: .practice)
            case .laterToday:
                HomeStatItem(kind: kind, value: counts.dueLaterToday, route: nil)
            case .streak:
                HomeStatItem(kind: kind, value: currentStreak(now: now), route: nil)
            case .totalCards:
                HomeStatItem(kind: kind, value: activeCardCount, route: cardListRoute)
            case .cardsStudied:
                HomeStatItem(kind: kind, value: deckStats.cardsStudied, route: cardListRoute)
            case .newCards:
                HomeStatItem(kind: kind, value: deckStats.newCards, route: cardListRoute)
            case .deckCompletion:
                HomeStatItem(kind: kind, value: deckStats.completionPercentage, route: cardListRoute)
            case .timeToday:
                HomeStatItem(kind: kind, value: timeSpentMinutes(.today, now: now), route: nil)
            case .timeWeek:
                HomeStatItem(kind: kind, value: timeSpentMinutes(.week, now: now), route: nil)
            case .timeAllTime:
                HomeStatItem(kind: kind, value: timeSpentMinutes(.allTime, now: now), route: nil)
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

/// The silhouette of a stat tile plus its remove badge: a rounded rect
/// (matching `StatTile`'s own corner radius, inset by the padding added to
/// fit the badge) unioned with a circle over the badge, centered on the
/// padded frame's top-leading corner. Used as the `.dragPreview` content
/// shape for a lifted tile so the system traces this silhouette instead of
/// drawing a plain rectangle sized to the padded frame — which would leave a
/// sharp corner showing past the tile's own rounded one.
private struct StatTileDragPreviewShape: Shape {
    var cornerRadius: CGFloat
    var badgeDiameter: CGFloat
    var badgeInset: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()

        let tileRect = CGRect(
            x: rect.minX + badgeInset,
            y: rect.minY + badgeInset,
            width: rect.width - 2 * badgeInset,
            height: rect.height - 2 * badgeInset
        )
        path.addRoundedRect(in: tileRect, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))

        let badgeRect = CGRect(
            x: rect.minX,
            y: rect.minY,
            width: badgeDiameter,
            height: badgeDiameter
        )
        path.addEllipse(in: badgeRect)

        return path
    }
}
