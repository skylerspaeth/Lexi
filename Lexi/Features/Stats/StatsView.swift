//
//  StatsView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/6/26.
//

import SwiftData
import SwiftUI

/// Where Home sends the user to see its stats: the sheet itself, optionally
/// with the row for a tapped stat tile highlighted.
struct StatsDestination: Hashable, Identifiable {
    var id: HomeStatKind? { highlightedKind }
    var highlightedKind: HomeStatKind?
}

struct StatsView: View {
    var highlightedKind: HomeStatKind?

    @Query private var decks: [Deck]
    @Query private var cards: [Card]
    @Query private var reviewStates: [ReviewState]
    @Query private var reviewEvents: [ReviewEvent]
    @Query private var settings: [AppSettings]
    @Environment(\.dismiss) private var dismiss
    @State private var highlightedRow: HomeStatKind?

    private static let appKinds = HomeStatKind.allCases.filter(\.isAppWide)
    private static let deckKinds = HomeStatKind.allCases.filter { !$0.isAppWide }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                let now = Date.now
                let deck = LexiDataService.activeDeck(from: decks, settings: settings)

                Section(AppStrings.statsAppSectionTitle) {
                    ForEach(Self.appKinds) { kind in
                        statRow(kind, deck: deck, now: now)
                    }
                }

                Section {
                    ForEach(Self.deckKinds) { kind in
                        statRow(kind, deck: deck, now: now)
                    }
                } header: {
                    Text(AppStrings.statsDeckSectionTitle)
                } footer: {
                    if let deck {
                        Text(AppStrings.statsDeckFooter(deckName: deck.name))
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
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button(AppStrings.doneTitle) { dismiss() } } }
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
            reviewEvents.count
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
        StatsView(highlightedKind: .timeWeek)
    }
    .modelContainer(LexiModelContainer.preview)
}
