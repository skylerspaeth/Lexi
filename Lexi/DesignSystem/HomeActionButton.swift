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
    /// Symbols differ in how much of their frame they fill at the same point
    /// size, so each button can nudge its icon to match the other's weight.
    var iconSize: CGFloat = 26
    /// The way into the main flow: its icon sits in an accent circle, which
    /// sets it apart without competing with the stat tiles' colors.
    var isPrimary = false

    var body: some View {
        // Neutral glass, with the icon as the only color. The row keeps its
        // tall, easy-to-hit height.
        HStack(spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(isPrimary ? .white : Color.accentColor)
                .frame(width: 36, height: 36)
                .background(isPrimary ? Color.accentColor : .clear, in: .circle)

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
        HomeActionButton(title: AppStrings.addWordTitle, systemImage: "rectangle.stack.badge.plus", iconSize: 22)
        HomeActionButton(title: AppStrings.practiceTitle, systemImage: "play.fill", iconSize: 18, isPrimary: true)
    }
    .padding()
}
