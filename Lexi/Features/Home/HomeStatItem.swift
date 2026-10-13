//
//  HomeStatItem.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/14/26.
//

import SwiftUI

/// A `HomeStatKind` paired with its current live value, so the grid can be
/// built from an array instead of one hand-written tile per stat (which is
/// what let one tile drift out of sync with the others before).
struct HomeStatItem: Identifiable {
    let kind: HomeStatKind
    let value: Int
    let route: HomeStatRoute?

    var id: String { kind.id }
    /// Most labels are fixed headings. The streak's has to agree with its
    /// number in languages that inflect nouns by count, so it's built from
    /// the value.
    var title: LocalizedStringKey {
        switch kind {
        case .streak: LocalizedStringKey(AppStrings.streakLabel(days: value))
        default: kind.title
        }
    }
    var symbol: String { kind.symbol }
    var gradient: [Color] { kind.gradient }
    var valueStyle: HomeStatValueStyle { kind.valueStyle }
}

enum HomeStatRoute: Hashable {
    case practice
    /// The Cards tab, with `filter` applied (an empty filter clears it).
    case cardList(deckID: UUID, filter: CardFilter)
}
