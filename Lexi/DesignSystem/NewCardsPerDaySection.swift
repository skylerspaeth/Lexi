//
//  NewCardsPerDaySection.swift
//  Lexi
//

import SwiftUI

/// How many new cards a day a deck brings into Practice, set in deck settings
/// and when importing a deck.
struct NewCardsPerDaySection: View {
    @Binding var count: Int

    var body: some View {
        Section {
            Stepper(value: $count, in: 0...100, step: 5) {
                LabeledContent(AppStrings.newCardsPerDayTitle, value: "\(count)")
            }
        } footer: {
            // Zero pauses new cards, which the number alone doesn't say.
            if count == 0 {
                Text(AppStrings.newCardsPerDayPausedFooter)
                    .foregroundStyle(.red)
            } else {
                Text(AppStrings.newCardsPerDayFooter)
            }
        }
    }
}
