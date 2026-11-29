//
//  HomeView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftData
import SwiftUI

struct HomeView: View {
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
                        DeckSwitcherButton()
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
            .deckSwitcherDestinations(for: .home, navigation: navigation)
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
                VoiceDownloadBanners()
                    .disabled(isEditingStats)
                    .opacity(isEditingStats ? 0.4 : 1)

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

    private var deckSummary: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            HomeStatGrid(
                items: currentStatItems(now: timeline.date),
                editedOrder: $editedStatOrder,
                isEditing: isEditingStats,
                onAdd: { isShowingAddStatSheet = true },
                tile: statTile
            )
        }
    }

    /// A tile outside edit mode, leading to what its number is about.
    @ViewBuilder
    private func statTile(for item: HomeStatItem) -> some View {
        let tile = StatTile(
            title: item.title,
            value: item.value,
            symbol: item.symbol,
            gradient: item.gradient,
            valueStyle: item.valueStyle
        )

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

    private func addToEdit(_ kind: HomeStatKind) {
        guard !editedStatOrder.contains(kind), editedStatOrder.count < HomeStatKind.maxVisibleCount else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            editedStatOrder.append(kind)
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
            reviewEvents: reviewEvents,
            deck: activeDeck,
            now: now,
            dayStartHour: LexiDataService.canonicalSettings(settings)?.dayStartHour ?? FSRSSchedulerService.defaultDayStartHour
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

/// A banner for each voice model on its way to the device, leading to Voice
/// Models. Nothing at all while none is. A view of its own, so a download's
/// progress doesn't re-evaluate the rest of Home.
private struct VoiceDownloadBanners: View {
    private let packStore = VoicePackStore.shared

    var body: some View {
        ForEach(packStore.presentPacks) { pack in
            switch packStore.state(of: pack) {
            case .downloading(let fraction): banner(for: pack, fraction: fraction)
            case .installing: banner(for: pack, fraction: nil)
            case .notInstalled, .installed, .failed: EmptyView()
            }
        }
    }

    /// `fraction` is nil once the download is being unpacked.
    private func banner(for pack: VoicePack, fraction: Double?) -> some View {
        NavigationLink {
            VoiceModelsView()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    if fraction == nil {
                        Text(AppStrings.generateUnpackingTitle)
                    } else {
                        Text(AppStrings.homeVoiceDownloadTitle(pack.modelName))
                    }
                    Spacer()
                    if let fraction {
                        Text(fraction, format: .percent.precision(.fractionLength(0)))
                            .monospacedDigit()
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)

                ProgressView(value: fraction ?? 1)
            }
            .padding(18)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
            .contentShape(.rect(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    HomeView()
        .environment(AppNavigation())
        .modelContainer(LexiModelContainer.preview)
}
