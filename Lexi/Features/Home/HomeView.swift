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
    @Query private var decks: [Deck]
    @Query private var cards: [Card]
    @Query private var reviewStates: [ReviewState]
    @Query private var reviewEvents: [ReviewEvent]
    @Query private var settings: [AppSettings]
    @Environment(\.modelContext) private var modelContext
    @State private var isShowingDecks = false
    @State private var deckPicker = DeckPickerController()
    @State private var isEditingStats = false
    @State private var editedStatOrder: [HomeStatKind] = []
    @State private var isShowingAddStatSheet = false
    @State private var draggedStatKind: HomeStatKind?
    @State private var isShowingAddWord = false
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
                        Button {
                            saveStatOrder()
                        } label: {
                            Image(systemName: "checkmark")
                        }
                        .accessibilityLabel(AppStrings.saveEditStatsAccessibility)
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
            .navigationDestination(isPresented: $isShowingDecks) {
                DecksView()
            }
            .sheet(isPresented: $isShowingAddWord) {
                AddWordSheet(deck: activeDeck)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $isShowingAddStatSheet) {
                AddStatTileSheet(availableItems: availableStatItems(now: .now)) { kind in
                    addToEdit(kind)
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        // Over the whole stack, navigation bar included, so the deck panel can
        // open from the toolbar button.
        .overlay {
            DeckPickerOverlay(
                controller: deckPicker,
                decks: recentDecks.map { DeckPickerEntry(id: $0.id, emoji: $0.emoji, name: $0.name) },
                activeDeckID: activeDeck?.id,
                onSelect: selectDeck(withID:),
                onManage: { isShowingDecks = true }
            )
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                deckSummary

                Button {
                    isShowingAddWord = true
                } label: {
                    HomeActionButton(
                        title: AppStrings.addWordTitle,
                        systemImage: "plus.circle.fill",
                        tint: .green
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
                        systemImage: "rectangle.stack.fill",
                        tint: .blue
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
                // Add Word/Practice rows, etc.), and every one of those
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
        // stat" placeholder, the Add Word/Practice rows sliding down). Keep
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
            NavigationLink {
                destinationView(for: item.route)
            } label: {
                tile
            }
            .buttonStyle(.plain)
            .allowsHitTesting(item.route != nil)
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

    @ViewBuilder
    private func destinationView(for route: HomeStatRoute?) -> some View {
        switch route {
        case .practice:
            PracticeView()
        case .cardList(let deckID):
            if let deck = decks.first(where: { $0.id == deckID }) {
                CardListView(deck: deck)
            }
        case nil:
            EmptyView()
        }
    }

    private var deckMenu: some View {
        DeckPickerButton(controller: deckPicker, currentDeck: currentDeckDisplay)
    }

    private func selectDeck(withID id: UUID) {
        guard let deck = availableDecks.first(where: { $0.id == id }) else { return }
        try? LexiDataService.setActiveDeck(deck, in: modelContext)
    }

    /// Decks as the switcher lists them: active first, then most recently active.
    private var recentDecks: [Deck] {
        LexiDataService.decksByRecentActivity(decks, activeDeckID: activeDeck?.id)
    }

    private var availableDecks: [Deck] {
        decks
            .filter { $0.deletedAt == nil }
            .sorted { $0.createdAt < $1.createdAt }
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
    HomeView()
        .modelContainer(LexiModelContainer.preview)
}

/// Sets `UINavigationItem.largeAttributedSubtitle`/`attributedSubtitle`
/// directly rather than SwiftUI's `.navigationSubtitle` or a `ToolbarItem`
/// at `.subtitle`/`.largeSubtitle`, because those either render at a fixed
/// size we can't restyle (not even through `UINavigationBarAppearance`'s
/// `subtitleTextAttributes`/`largeSubtitleTextAttributes`) or center the
/// subtitle regardless of the content view's own alignment — this app
/// wants it left-aligned under the title, at a specific font/color.
///
/// UIKit builds its compact title view lazily and won't always re-derive
/// it from a later `attributedSubtitle` property write. This shows up on
/// cold launch: the first layout pass can happen with placeholder text,
/// before the real deck has loaded, and there's no documented signal for
/// exactly when it becomes safe to write the real value so the compact
/// view actually picks it up. Rather than guess that timing again, just
/// keep re-applying (text + a `prefersLargeTitles` toggle, which forces
/// UIKit to rebuild both title representations) for the first couple of
/// seconds after this view attaches — cheap, and lands correctly
/// regardless of how long the data takes to settle on a given device.
///
/// That rebuild is only safe while the screen is settled. Toggling
/// `prefersLargeTitles` changes the navigation bar's height, and if it
/// happens in the middle of a push or pop, UIKit can leave the screen's
/// scroll view offset by the height of the large title. Home then comes
/// back scrolled down, with its title collapsed, even though it has too
/// little content to scroll. So the retries run only the first time this
/// attaches (returning from a pushed screen re-attaches it, and would
/// otherwise re-run them), a later rebuild happens only when the subtitle
/// actually changes, and none of them run during a transition.
private struct NavigationItemSubtitleConfigurator: UIViewRepresentable {
    var subtitle: String

    func makeUIView(context: Context) -> UIView {
        let hostView = SubtitleHostView()
        hostView.onMoveToWindow = { [weak hostView] in
            guard let hostView else { return }
            if hostView.hasScheduledInitialRetries {
                // Coming back from a pushed screen: the subtitle is already
                // in place, so there is nothing to rebuild.
                Self.apply(to: hostView, rebuildsTitles: false)
            } else {
                hostView.hasScheduledInitialRetries = true
                Self.scheduleRetries(for: hostView)
            }
        }
        return hostView
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let hostView = uiView as? SubtitleHostView else { return }
        let subtitleChanged = hostView.subtitle != subtitle
        hostView.subtitle = subtitle
        Self.apply(to: hostView, rebuildsTitles: subtitleChanged)
    }

    private static let retryDelays: [Double] = [0, 0.05, 0.1, 0.2, 0.4, 0.8, 1.5, 2.5]

    private static func scheduleRetries(for hostView: SubtitleHostView) {
        for delay in retryDelays {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak hostView] in
                guard let hostView else { return }
                apply(to: hostView, rebuildsTitles: true)
            }
        }
    }

    private static func apply(to hostView: SubtitleHostView, rebuildsTitles: Bool) {
        guard let viewController = hostView.parentViewController,
              let subtitle = hostView.subtitle else { return }
        let item = viewController.navigationItem

        var large = AttributedString(subtitle)
        large.font = UIFont.preferredFont(forTextStyle: .body)
        large.foregroundColor = UIColor.secondaryLabel
        item.largeAttributedSubtitle = large

        // Without this, the compact bar has no subtitle counterpart to
        // interpolate/crossfade into as the large title collapses on
        // scroll (e.g. an interactive drag that doesn't fully commit),
        // so only the title animates and the subtitle just pops away.
        var compact = AttributedString(subtitle)
        compact.font = UIFont.preferredFont(forTextStyle: .footnote)
        compact.foregroundColor = UIColor.secondaryLabel
        item.attributedSubtitle = compact

        // Only rebuild while this screen is showing and nothing is animating.
        if rebuildsTitles,
           let navigationController = viewController.navigationController,
           navigationController.topViewController === viewController,
           navigationController.transitionCoordinator == nil {
            let navigationBar = navigationController.navigationBar
            let prefersLargeTitles = navigationBar.prefersLargeTitles
            navigationBar.prefersLargeTitles = !prefersLargeTitles
            navigationBar.prefersLargeTitles = prefersLargeTitles
            navigationBar.setNeedsLayout()
            navigationBar.layoutIfNeeded()
        }
    }

    final class SubtitleHostView: UIView {
        var subtitle: String?
        var hasScheduledInitialRetries = false
        var onMoveToWindow: (() -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                onMoveToWindow?()
            }
        }
    }
}

private extension UIResponder {
    var parentViewController: UIViewController? {
        next as? UIViewController ?? next?.parentViewController
    }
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
