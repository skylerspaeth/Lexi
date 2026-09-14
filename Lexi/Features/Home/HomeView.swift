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
    @State private var isShowingDecks = false
    @State private var isEditingStats = false
    @State private var editedStatOrder: [HomeStatKind] = []
    @State private var isShowingAddStatSheet = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(currentDeckDisplay.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel(AppStrings.currentDeckAccessibility(currentDeckDisplay.name))
                    deckSummary

                    NavigationLink {
                        AddWordView()
                    } label: {
                        HomeActionButton(
                            title: AppStrings.addWordTitle,
                            systemImage: "plus.circle.fill",
                            tint: .green
                        )
                    }
                    .buttonStyle(.plain)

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

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16.5) // this hacky number seems to be what's necessary to get title and subtitle to align. we can't use official SwiftUI subtitle since its too small and you have no control over its size
                .padding(.top, -6)
                .padding(.bottom, 20)
            }
            .navigationTitle(AppStrings.appName)
            .toolbarTitleDisplayMode(.large)
            .toolbar {
                if isEditingStats {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            isEditingStats = false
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
                            editedStatOrder = persistedStatOrder
                            isEditingStats = true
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
            .sheet(isPresented: $isShowingAddStatSheet) {
                AddStatTileSheet(availableKinds: availableStatKinds) { kind in
                    addToEdit(kind)
                }
            }
        }
    }

    private var deckSummary: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let items = statItems(for: displayedStatOrder, now: timeline.date)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                ForEach(items) { item in
                    statTile(for: item)
                }

                if isEditingStats && editedStatOrder.count < HomeStatKind.maxVisibleCount {
                    addStatPlaceholder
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
            gradient: item.gradient
        )

        if isEditingStats {
            tile
                .overlay(alignment: .topLeading) {
                    removeBadge(for: item.kind)
                }
                .draggable(item.kind.rawValue)
                .dropDestination(for: String.self) { droppedValues, _ in
                    return handleDrop(droppedValues, onto: item.kind)
                }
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
        }
        .buttonStyle(.plain)
    }

    private func handleDrop(_ droppedValues: [String], onto kind: HomeStatKind) -> Bool {
        guard let draggedRaw = droppedValues.first,
              let draggedKind = HomeStatKind(rawValue: draggedRaw),
              draggedKind != kind,
              let fromIndex = editedStatOrder.firstIndex(of: draggedKind),
              let toIndex = editedStatOrder.firstIndex(of: kind) else { return false }

        withAnimation {
            editedStatOrder.move(
                fromOffsets: IndexSet(integer: fromIndex),
                toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex
            )
        }
        return true
    }

    private func addToEdit(_ kind: HomeStatKind) {
        guard !editedStatOrder.contains(kind), editedStatOrder.count < HomeStatKind.maxVisibleCount else { return }
        editedStatOrder.append(kind)
    }

    private func removeFromEdit(_ kind: HomeStatKind) {
        editedStatOrder.removeAll { $0 == kind }
    }

    private func saveStatOrder() {
        try? LexiDataService.setHomeStatOrder(editedStatOrder.map(\.rawValue), in: modelContext)
        isEditingStats = false
    }

    private var persistedStatOrder: [HomeStatKind] {
        let rawValues = settings.sorted { $0.createdAt < $1.createdAt }.first?.homeStatOrder ?? []
        return HomeStatKind.order(from: rawValues)
    }

    private var displayedStatOrder: [HomeStatKind] {
        isEditingStats ? editedStatOrder : persistedStatOrder
    }

    private var availableStatKinds: [HomeStatKind] {
        HomeStatKind.allCases.filter { !editedStatOrder.contains($0) }
    }

    private func statItems(for order: [HomeStatKind], now: Date) -> [HomeStatItem] {
        let counts = practiceCounts(now: now)

        return order.map { kind in
            switch kind {
            case .dueNow:
                HomeStatItem(kind: kind, value: counts.dueNow, route: .practice)
            case .laterToday:
                HomeStatItem(kind: kind, value: counts.dueLaterToday, route: nil)
            case .streak:
                HomeStatItem(kind: kind, value: currentStreak(now: now), route: nil)
            case .totalCards:
                HomeStatItem(kind: kind, value: activeCardCount, route: activeDeck.map { .cardList(deckID: $0.id) })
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
        Menu {
            ForEach(availableDecks) { deck in
                Button {
                    try? LexiDataService.setActiveDeck(deck, in: modelContext)
                } label: {
                    HStack {
                        Text("\(deck.emoji)   \(deck.name)")

                        if deck.id == activeDeck?.id {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if availableDecks.isEmpty {
                Text(AppStrings.noDecksAvailable)
            }

            Divider()

            Button {
                isShowingDecks = true
            } label: {
                Label(AppStrings.myDecksTitle, systemImage: "rectangle.stack")
            }
        } label: {
            CurrentDeckBadge(deck: currentDeckDisplay)
        }
        .accessibilityLabel(AppStrings.switchDeckAccessibility)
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
}

#Preview {
    HomeView()
        .modelContainer(LexiModelContainer.preview)
}
