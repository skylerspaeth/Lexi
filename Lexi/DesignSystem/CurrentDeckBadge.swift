//
//  CurrentDeckBadge.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftUI

struct CurrentDeckBadge: View {
    var deck: DeckDisplay

    var body: some View {
        HStack(spacing: 6) {
            Text(deck.emoji)
                .font(.title3)

            Image(systemName: "chevron.down")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    CurrentDeckBadge(deck: DeckDisplay(id: UUID(), emoji: "🌎", name: "My Words"))
        .padding()
}
