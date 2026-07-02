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
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                metric(AppStrings.cardsInDeckTitle, value: "\(activeCardCount)")
                metric(AppStrings.dueTodayTitle, value: "\(practiceCounts.dueToday)")
                metric(AppStrings.newCardsTitle, value: "\(practiceCounts.newCardsAvailable)")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
    }

    private func metric(_ title: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title2.weight(.bold))

            Text(title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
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
                Label(AppStrings.manageDecksTitle, systemImage: "rectangle.stack")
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

    private var practiceCounts: PracticeCounts {
        PracticeQueueService.counts(
            cards: cards,
            reviewStates: reviewStates,
            deck: activeDeck
        )
    }
}

#Preview {
    HomeView()
        .modelContainer(LexiModelContainer.preview)
}
