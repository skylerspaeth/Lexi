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
    var title: LocalizedStringKey { kind.title }
    var symbol: String { kind.symbol }
    var gradient: [Color] { kind.gradient }
    var valueStyle: HomeStatValueStyle { kind.valueStyle }
}

enum HomeStatRoute: Hashable {
    case practice
    case cardList(deckID: UUID)
}
