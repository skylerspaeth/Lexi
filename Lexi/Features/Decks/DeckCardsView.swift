//
//  DeckCardsView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 7/1/26.
//

import SwiftData
import SwiftUI

struct DeckCardsView: View {
    let deck: Deck

    @Environment(\.modelContext) private var modelContext
    @Query private var cards: [Card]
    @Query private var reviewStates: [ReviewState]
    @Query private var settings: [AppSettings]
    @State private var exportState: ExportDeckState?

    var body: some View {
        List {
            ForEach(activeCards) { card in
                NavigationLink {
                    CardDetailView(
                        card: card,
                        reviewState: reviewState(for: card),
                        isDebugModeEnabled: isDebugModeEnabled
                    )
                } label: {
                    CardRowView(
                        card: card,
                        reviewState: reviewState(for: card),
                        isDebugModeEnabled: isDebugModeEnabled
                    )
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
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

            if activeCards.isEmpty {
                ContentUnavailableView(AppStrings.noCardsTitle, systemImage: "rectangle.stack.badge.minus")
            }
        }
        .navigationTitle(deck.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    exportState = ExportDeckState(deck: deck)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel(AppStrings.exportDeckAccessibility)
            }
        }
        .sheet(item: $exportState) { state in
            ExportDeckSheet(state: state)
        }
    }

    private var activeCards: [Card] {
        LexiDataService.activeCards(in: cards, for: deck)
            .sorted { $0.createdAt < $1.createdAt }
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

private struct CardRowView: View {
    let card: Card
    let reviewState: ReviewState?
    let isDebugModeEnabled: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(card.frontText)
                .font(.body.weight(.semibold))
                .lineLimit(2)

            Text(card.backText ?? AppStrings.localized("practice.noAnswer.title"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            if isDebugModeEnabled {
                let metrics = ReviewDebugMetricsService.metrics(for: reviewState)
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

private struct CardDetailView: View {
    let card: Card
    let reviewState: ReviewState?
    let isDebugModeEnabled: Bool

    var body: some View {
        List {
            Section(AppStrings.frontTextTitle) {
                Text(card.frontText)
            }

            Section(AppStrings.backTextTitle) {
                Text(card.backText ?? AppStrings.localized("practice.noAnswer.title"))
                    .foregroundStyle(card.backText == nil ? .secondary : .primary)
            }

            if isDebugModeEnabled {
                DebugMetricsSection(metrics: ReviewDebugMetricsService.metrics(for: reviewState))
            }
        }
        .navigationTitle(AppStrings.cardsTitle)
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
        DeckCardsView(deck: Deck(name: "Spanish", emoji: "🇪🇸"))
    }
    .modelContainer(LexiModelContainer.preview)
}
