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

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: systemImage)
                .font(.title2.weight(.semibold))
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.16), in: Circle())
                .foregroundStyle(tint)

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
        HomeActionButton(title: AppStrings.addWordTitle, systemImage: "plus.circle.fill", tint: .green)
        HomeActionButton(title: AppStrings.practiceTitle, systemImage: "rectangle.stack.fill", tint: .blue)
    }
    .padding()
}
