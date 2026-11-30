//
//  HomeActionButton.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import SwiftUI

struct HomeActionButton: View {
    var title: LocalizedStringKey
    var systemImage: String
    var tint: Color
    /// Symbols differ in how much of their frame they fill at the same point
    /// size, so each button can nudge its icon to match the other's weight.
    var iconSize: CGFloat = 26

    var body: some View {
        // Neutral glass like the stat tiles, with the icon as the only color.
        // Icon leads (no backdrop circle), and the row keeps its tall,
        // easy-to-hit height.
        HStack(spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)

            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)

            Spacer(minLength: 12)

            Image(systemName: "chevron.right")
                .font(.headline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 84)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
        .contentShape(.rect(cornerRadius: 24, style: .continuous))
    }
}

#Preview {
    VStack {
        HomeActionButton(title: AppStrings.addWordTitle, systemImage: "rectangle.stack.badge.plus", tint: .accentColor, iconSize: 22)
        HomeActionButton(title: AppStrings.practiceTitle, systemImage: "play.fill", tint: .green)
    }
    .padding()
}
