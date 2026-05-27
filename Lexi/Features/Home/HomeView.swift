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
    @Query private var settings: [AppSettings]
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(currentDeck.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel(AppStrings.currentDeckAccessibility(currentDeck.name))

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
        }
    }

    private var deckMenu: some View {
        Menu {
            let availableDecks = decks.filter { $0.deletedAt == nil }

            ForEach(availableDecks) { deck in
                Button {
                    if let appSettings = settings.first {
                        appSettings.activeDeckID = deck.id
                        appSettings.updatedAt = Date()
                        try? modelContext.save()
                    }
                } label: {
                    HStack {
                        Text("\(deck.emoji)   \(deck.name)")

                        if deck.id == currentDeck.id {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if availableDecks.isEmpty {
                Text(AppStrings.noDecksAvailable)
            }
        } label: {
            CurrentDeckBadge(deck: currentDeck)
        }
        .accessibilityLabel(AppStrings.switchDeckAccessibility)
    }

    private var currentDeck: DeckDisplay {
        let activeDeckID = settings.first?.activeDeckID
        let availableDecks = decks.filter { $0.deletedAt == nil }
        let deck = availableDecks.first { $0.id == activeDeckID } ?? availableDecks.first

        guard let deck else {
            return .placeholder
        }

        return DeckDisplay(
            id: deck.id,
            emoji: deck.emoji,
            name: deck.name
        )
    }
}

#Preview {
    HomeView()
        .modelContainer(LexiModelContainer.preview)
}
