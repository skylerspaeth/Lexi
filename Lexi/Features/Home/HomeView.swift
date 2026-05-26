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

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                NavigationLink {
                    AddWordView()
                } label: {
                    HomeActionButton(title: "Add Word", systemImage: "plus.circle.fill", tint: .green)
                }
                .buttonStyle(.plain)

                NavigationLink {
                    PracticeView()
                } label: {
                    HomeActionButton(title: "Practice", systemImage: "rectangle.stack.fill", tint: .blue)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
            }
            .padding(20)
            .navigationTitle("Lexi")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        DecksView()
                    } label: {
                        CurrentDeckBadge(deck: currentDeck)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Switch deck")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
        }
    }

    private var currentDeck: DeckDisplay {
        let activeDeckID = settings.first?.activeDeckID
        let availableDecks = decks.filter { $0.deletedAt == nil }
        let deck = availableDecks.first { $0.id == activeDeckID } ?? availableDecks.first

        guard let deck else {
            return .placeholder
        }

        return DeckDisplay(id: deck.id, emoji: deck.emoji, name: deck.name)
    }
}

#Preview {
    HomeView()
        .modelContainer(LexiModelContainer.preview)
}
