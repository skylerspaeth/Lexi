//
//  StatsView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/6/26.
//

import SwiftData
import SwiftUI

/// Where Home sends the user when a stat tile is tapped: the stats page that
/// holds that tile's stat, with its row highlighted.
struct StatsDestination: Hashable, Identifiable {
    var id: HomeStatKind { kind }
    var kind: HomeStatKind
}

/// The deck's own stats live in its settings page and the app-wide ones in
/// Settings, so each page shows only one kind.
struct StatsView: View {
    enum Scope {
        case app
        case deck(Deck)
    }

    var scope: Scope
    var highlightedKind: HomeStatKind?

    @Query private var decks: [Deck]
    @Query private var cards: [Card]
    @Query private var reviewStates: [ReviewState]
    @Query private var reviewEvents: [ReviewEvent]
    @Query private var settings: [AppSettings]
    @State private var highlightedRow: HomeStatKind?

    var body: some View {
        ScrollViewReader { proxy in
            List {
                let now = Date.now

                Section {
                    ForEach(kinds) { kind in
                        statRow(kind, deck: deck, now: now)
                    }
                } footer: {
                    if let deck {
                        Text(AppStrings.statsDeckFooter(deckName: deck.name))
                    } else {
                        Text(AppStrings.globalStatsFooter)
                    }
                }
            }
            .task {
                guard let highlightedKind else { return }
                // Let the sheet finish presenting before scrolling and highlighting, so
                // the row isn't already settled by the time it is visible.
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation {
                    proxy.scrollTo(highlightedKind, anchor: .center)
                    highlightedRow = highlightedKind
                }
                try? await Task.sleep(for: .seconds(1.6))
                withAnimation(.easeOut(duration: 0.6)) {
                    highlightedRow = nil
                }
            }
        }
        .navigationTitle(AppStrings.statsTitle)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var deck: Deck? {
        if case .deck(let deck) = scope { deck } else { nil }
    }

    private var kinds: [HomeStatKind] {
        HomeStatKind.allCases.filter { kind in
            if case .app = scope { kind.isAppWide } else { !kind.isAppWide }
        }
    }

    private func statRow(_ kind: HomeStatKind, deck: Deck?, now: Date) -> some View {
        LabeledContent {
            Text(formatted(value(for: kind, deck: deck, now: now), style: kind.valueStyle))
                .monospacedDigit()
        } label: {
            Label {
                Text(kind.title)
            } icon: {
                Image(systemName: kind.symbol)
                    .foregroundStyle(kind.gradient.first ?? .accentColor)
            }
        }
        .id(kind)
        .listRowBackground(highlightedRow == kind ? Color(.systemGray4) : nil)
    }

    private func value(for kind: HomeStatKind, deck: Deck?, now: Date) -> Int {
        switch kind {
        case .dueNow:
            practiceCounts(deck: deck, now: now).dueNow
        case .laterToday:
            practiceCounts(deck: deck, now: now).dueLaterToday
        case .streak:
            StreakService.currentStreak(reviewEvents: reviewEvents, now: now)
        case .totalCards:
            LexiDataService.activeCards(in: cards, for: deck).count
        case .cardsStudied:
            PracticeStatsService.stats(cards: cards, reviewStates: reviewStates, deck: deck).cardsStudied
        case .newCards:
            PracticeStatsService.stats(cards: cards, reviewStates: reviewStates, deck: deck).newCards
        case .deckCompletion:
            PracticeStatsService.stats(cards: cards, reviewStates: reviewStates, deck: deck).completionPercentage
        case .timeToday:
            PracticeStatsService.timeSpentMinutes(reviewEvents: reviewEvents, deck: deck, range: .today, now: now)
        case .timeWeek:
            PracticeStatsService.timeSpentMinutes(reviewEvents: reviewEvents, deck: deck, range: .week, now: now)
        case .timeAllTime:
            PracticeStatsService.timeSpentMinutes(reviewEvents: reviewEvents, deck: deck, range: .allTime, now: now)
        case .totalDecks:
            PracticeStatsService.totalDecks(decks: decks)
        case .totalCardsAllDecks:
            PracticeStatsService.totalCardsAllDecks(cards: cards, decks: decks)
        case .totalReviews:
            PracticeStatsService.totalReviewsAllDecks(reviewEvents: reviewEvents)
        case .timeAllDecks:
            PracticeStatsService.timeSpentMinutesAllDecks(reviewEvents: reviewEvents)
        }
    }

    private func practiceCounts(deck: Deck?, now: Date) -> PracticeCounts {
        PracticeQueueService.counts(
            cards: cards,
            reviewStates: reviewStates,
            reviewEvents: reviewEvents,
            deck: deck,
            now: now,
            dayStartHour: LexiDataService.canonicalSettings(settings)?.dayStartHour ?? FSRSSchedulerService.defaultDayStartHour
        )
    }

    /// Full numbers rather than the tile's "12.5k" shorthand: there is room.
    private func formatted(_ value: Int, style: HomeStatValueStyle) -> String {
        switch style {
        case .count: value.formatted()
        case .percentage: (Double(value) / 100).formatted(.percent.precision(.fractionLength(0)))
        case .durationMinutes: StatTile.formattedDuration(minutes: value)
        }
    }
}

#Preview {
    NavigationStack {
        StatsView(scope: .app, highlightedKind: .totalReviews)
    }
    .modelContainer(LexiModelContainer.preview)
}
