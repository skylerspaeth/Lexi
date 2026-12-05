//
//  FetchingDecksView.swift
//  Lexi
//

import SwiftUI

/// Shown to a returning user while their decks download from iCloud. It can
/// always be left, so nobody is stuck if they never arrive.
struct FetchingDecksView: View {
    let onSkip: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(AppStrings.fetchingTitle, systemImage: "icloud.and.arrow.down")
        } description: {
            VStack(spacing: 24) {
                Text(AppStrings.fetchingMessage)
                ProgressView()
                    .controlSize(.large)
            }
        } actions: {
            Button(AppStrings.fetchingSkip, action: onSkip)
        }
    }
}

#Preview {
    FetchingDecksView {}
}
