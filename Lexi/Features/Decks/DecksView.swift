//
//  DecksView.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftData
import SwiftUI

struct DecksView: View {
    @Query private var decks: [Deck]

    var body: some View {
        List {
            ForEach(decks.filter { $0.deletedAt == nil }) { deck in
                HStack(spacing: 12) {
                    Text(deck.emoji)
                        .font(.title2)

                    Text(deck.name)
                        .font(.body.weight(.medium))
                }
            }

            if decks.filter({ $0.deletedAt == nil }).isEmpty {
                ContentUnavailableView(AppStrings.noDecksTitle, systemImage: "rectangle.stack.badge.plus")
            }
        }
        .navigationTitle(AppStrings.decksTitle)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                } label: {
                    Image(systemName: "plus")
                }
                .disabled(true)
                .accessibilityLabel(AppStrings.addDeckAccessibility)
            }
        }
    }
}

#Preview {
    NavigationStack {
        DecksView()
    }
    .modelContainer(LexiModelContainer.preview)
}
