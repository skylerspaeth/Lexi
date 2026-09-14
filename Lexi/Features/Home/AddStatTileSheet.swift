//
//  AddStatTileSheet.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/14/26.
//

import SwiftUI

/// Lets the user tap in one of the stat kinds currently hidden from the home
/// screen grid. Presented while editing the home screen's stat layout.
struct AddStatTileSheet: View {
    let availableKinds: [HomeStatKind]
    let onSelect: (HomeStatKind) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if availableKinds.isEmpty {
                    ContentUnavailableView(
                        AppStrings.addStatEmptyTitle,
                        systemImage: "checkmark.circle"
                    )
                } else {
                    List(availableKinds) { kind in
                        Button {
                            onSelect(kind)
                            dismiss()
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: kind.symbol)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 32, height: 32)
                                    .background(
                                        LinearGradient(
                                            colors: kind.gradient,
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        in: .rect(cornerRadius: 9)
                                    )

                                Text(kind.title)
                                    .foregroundStyle(.primary)

                                Spacer()

                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                }
            }
            .navigationTitle(AppStrings.addStatTitle)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppStrings.cancelTitle) {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    AddStatTileSheet(availableKinds: [.streak, .totalCards]) { _ in }
}
