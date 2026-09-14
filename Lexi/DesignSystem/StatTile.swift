//
//  StatTile.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/13/26.
//

import SwiftUI

struct StatTile: View {
    var title: LocalizedStringKey
    var value: Int
    var symbol: String
    var gradient: [Color]

    /// Both the tile's outer padding and the gap between the icon row and the
    /// label use this same value, so the whitespace above the icon matches
    /// the whitespace below it.
    private static let contentSpacing: CGFloat = 16

    /// Every icon is boxed to this same size, since different SF Symbols
    /// (e.g. "tray.full.fill" vs "flame.fill") have different natural glyph
    /// heights at the same font — without this, each tile's height would
    /// vary slightly depending on which symbol it happens to show.
    private static let iconSlotSize: CGFloat = 24

    var body: some View {
        // The icon and number are overlaid on top of an invisible layout
        // skeleton (a hidden icon + the label) so the label's position is
        // driven by the icon's fixed slot height, not the taller number's
        // height or the particular symbol's natural glyph bounds.
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: Self.contentSpacing) {
                Color.clear
                    .frame(width: Self.iconSlotSize, height: Self.iconSlotSize)

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }

            Image(systemName: symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: Self.iconSlotSize, height: Self.iconSlotSize)

            Text(Self.formattedCount(value))
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .offset(y: -6)
        }
        .padding(Self.contentSpacing)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(.rect(cornerRadius: 24))
    }

    static func formattedCount(_ count: Int) -> String {
        guard count >= 1000 else { return "\(count)" }

        let thousands = Double(count) / 1000
        let decimals = thousands < 10 ? 1 : 0
        return "\(thousands.formatted(.number.precision(.fractionLength(0...decimals))))k"
    }
}

#Preview {
    Grid(horizontalSpacing: 12, verticalSpacing: 12) {
        GridRow {
            StatTile(title: "Now", value: 8, symbol: "bolt.circle.fill", gradient: StatTile.greenGradient)
            StatTile(title: "Later Today", value: 12500, symbol: "clock.fill", gradient: StatTile.orangeGradient)
        }
        GridRow {
            StatTile(title: "Total", value: 132, symbol: "tray.full.fill", gradient: StatTile.blueGradient)
            StatTile(title: "Streak", value: 24, symbol: "flame.fill", gradient: StatTile.redGradient)
        }
    }
    .padding()
}

extension StatTile {
    static let greenGradient: [Color] = [
        Color(red: 0.45, green: 0.85, blue: 0.50),
        Color(red: 0.10, green: 0.55, blue: 0.30)
    ]

    static let orangeGradient: [Color] = [
        Color(red: 1.00, green: 0.78, blue: 0.35),
        Color(red: 0.92, green: 0.45, blue: 0.15)
    ]

    static let blueGradient: [Color] = [
        Color(red: 0.45, green: 0.75, blue: 1.00),
        Color(red: 0.15, green: 0.40, blue: 0.95)
    ]

    static let redGradient: [Color] = [
        Color(red: 1.00, green: 0.55, blue: 0.35),
        Color(red: 0.85, green: 0.12, blue: 0.20)
    ]
}
