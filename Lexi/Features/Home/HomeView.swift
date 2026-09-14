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
                ToolbarItem(placement: .topBarLeading) {
                    deckMenu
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
            .navigationDestination(isPresented: $isShowingDecks) {
                DecksView()
            }
        }
    }

    private var deckSummary: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let rows = statItems(now: timeline.date).chunked(into: 2)

            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    GridRow {
                        ForEach(row) { item in
                            NavigationLink {
                                destinationView(for: item.route)
                            } label: {
                                StatTile(
                                    title: item.title,
                                    value: item.value,
                                    symbol: item.symbol,
                                    gradient: item.gradient
                                )
                            }
                            .buttonStyle(.plain)
                            .frame(maxWidth: .infinity)
                            .allowsHitTesting(item.route != nil)
                        }
                    }
                }
            }
        }
    }

    private func statItems(now: Date) -> [HomeStatItem] {
        let counts = practiceCounts(now: now)

        return [
            HomeStatItem(
                id: "now",
                title: AppStrings.nowTitle,
                value: counts.dueNow,
                symbol: "bolt.circle.fill",
                gradient: StatTile.greenGradient,
                route: .practice
            ),
            HomeStatItem(
                id: "laterToday",
                title: AppStrings.laterTodayTitle,
                value: counts.dueLaterToday,
                symbol: "clock.fill",
                gradient: StatTile.orangeGradient,
                route: nil
            ),
            HomeStatItem(
                id: "streak",
                title: AppStrings.streakTitle,
                value: currentStreak(now: now),
                symbol: "flame.fill",
                gradient: StatTile.redGradient,
                route: nil
            ),
            HomeStatItem(
                id: "total",
                title: AppStrings.totalTitle,
                value: activeCardCount,
                symbol: "tray.full.fill",
                gradient: StatTile.blueGradient,
                route: activeDeck.map { .cardList(deckID: $0.id) }
            )
        ]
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

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return [self] }

        return stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}
