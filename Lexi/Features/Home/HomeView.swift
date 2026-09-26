//
//  HomeView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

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
    @State private var draggedStatKind: HomeStatKind?
    /// False while a pushed screen (Practice, Settings, ...) covers Home. Home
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
                            draggedStatKind = nil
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
                            draggedStatKind = nil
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
            .onDrop(of: [.text], isTargeted: nil) { _ in
                // Belt-and-suspenders: a drag can be released anywhere
                // on screen (overshoot past the grid, over the disabled
                // Add Card/Practice rows, etc.), and every one of those
                // releases needs to clear the dimmed "being dragged"
                // tile — otherwise it stays stuck until the tile
                // happens to be dragged again.
                draggedStatKind = nil
                return true
            }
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

    private var deckSummary: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let items = currentStatItems(now: timeline.date)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                ForEach(items) { item in
                    statTile(for: item)
                        .transition(.scale.combined(with: .opacity))
                }

                if isEditingStats && editedStatOrder.count < HomeStatKind.maxVisibleCount {
                    addStatPlaceholder
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .onDrop(of: [.text], isTargeted: nil) { _ in
                // Safety net for a drag released in the grid's gutters,
                // outside every tile's own drop target.
                draggedStatKind = nil
                return true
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
                .overlay(alignment: .topLeading) {
                    removeBadge(for: item.kind)
                }
                .onDrag {
                    draggedStatKind = item.kind
                    return NSItemProvider(object: item.kind.rawValue as NSString)
                } preview: {
                    // A plain, badge-free snapshot for the floating drag
                    // image — the overlaid remove button isn't part of the
                    // tile's own bounds, so letting the system snapshot the
                    // live (badged) view crops it awkwardly mid-drag.
                    tile.frame(width: 170)
                }
                .onDrop(
                    of: [.text],
                    delegate: HomeStatDropDelegate(
                        kind: item.kind,
                        order: $editedStatOrder,
                        draggedKind: $draggedStatKind
                    )
                )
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
        .onDrop(of: [.text], isTargeted: nil) { _ in
            // Not a real reorder target — just a safety net so a drag that
            // ends here still clears the dimmed "being dragged" tile.
            draggedStatKind = nil
            return true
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
        draggedStatKind = nil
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

/// Reorders `order` live as the dragged tile hovers over another tile,
/// mirroring the classic Home Screen swap-in-place feel rather than only
/// reacting once the finger lifts. Forcing `.move` in `dropUpdated` is what
/// keeps the system drag cursor from showing the "+" (copy) badge.
private struct HomeStatDropDelegate: DropDelegate {
    let kind: HomeStatKind
    @Binding var order: [HomeStatKind]
    @Binding var draggedKind: HomeStatKind?

    func dropEntered(info: DropInfo) {
        guard let draggedKind, draggedKind != kind,
              let fromIndex = order.firstIndex(of: draggedKind),
              let toIndex = order.firstIndex(of: kind) else { return }

        withAnimation {
            order.move(
                fromOffsets: IndexSet(integer: fromIndex),
                toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex
            )
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedKind = nil
        return true
    }
}
