//
//  DeckDisplay.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation

nonisolated struct DeckDisplay: Equatable {
    var id: UUID?
    var emoji: String
    var name: String

    static let placeholder = DeckDisplay(id: nil, emoji: "🌎", name: AppStrings.localized("decks.empty.title"))
}
