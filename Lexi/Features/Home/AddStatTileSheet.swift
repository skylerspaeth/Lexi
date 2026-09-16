//
//  AddStatTileSheet.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/14/26.
//

import SwiftUI

/// Lets the user tap in one of the stat kinds currently hidden from the home
/// screen grid. Reuses `StatTile` directly (with each stat's real current
/// value) so what they see here is exactly what lands on the home screen.
struct AddStatTileSheet: View {
    let availableItems: [HomeStatItem]
    let onSelect: (HomeStatKind) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if availableItems.isEmpty {
                    ContentUnavailableView(
                        AppStrings.addStatEmptyTitle,
                        systemImage: "checkmark.circle"
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                            ForEach(availableItems) { item in
                                Button {
                                    onSelect(item.kind)
                                    dismiss()
                                } label: {
                                    StatTile(
                                        title: item.title,
                                        value: item.value,
                                        symbol: item.symbol,
                                        gradient: item.gradient,
                                        valueStyle: item.valueStyle
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle(AppStrings.addStatTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(AppStrings.doneTitle) {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    AddStatTileSheet(
        availableItems: [
            HomeStatItem(kind: .streak, value: 24, route: nil),
            HomeStatItem(kind: .totalCards, value: 132, route: nil)
        ]
    ) { _ in }
}
