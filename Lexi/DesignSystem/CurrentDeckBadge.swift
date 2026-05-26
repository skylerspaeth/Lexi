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
        HStack(spacing: 8) {
            Text(deck.emoji)
                .font(.title3)

            Text(deck.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Image(systemName: "chevron.down")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.thinMaterial, in: Capsule())
    }
}

#Preview {
    CurrentDeckBadge(deck: DeckDisplay(id: UUID(), emoji: "🌎", name: "My Words"))
        .padding()
}
