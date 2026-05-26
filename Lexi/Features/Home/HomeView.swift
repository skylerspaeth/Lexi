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
            }
            .navigationTitle("Lexi")
            .navigationSubtitle(currentDeck.name)
            .toolbarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .largeSubtitle) {
                    Text(currentDeck.name)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.top, 6)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        let availableDecks = decks.filter { $0.deletedAt == nil }
                        ForEach(availableDecks) { deck in
                            Button {
                                if let settings = settings.first {
                                    settings.activeDeckID = deck.id
                                    settings.updatedAt = Date()
                                    try? modelContext.save()
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Text(deck.emoji)
                                    Text(deck.name)
                                        .font(.body)
                                    if deck.id == currentDeck.id {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }

                        if decks.filter({ $0.deletedAt == nil }).isEmpty {
                            Text("No Decks Available")
                        }
                    } label: {
                        CurrentDeckBadge(deck: currentDeck)
                    }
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
