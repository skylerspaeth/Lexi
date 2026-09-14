//
//  HomeStatItem.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/14/26.
//

import SwiftUI

/// A single data-driven entry for one of the home screen's stat pills, so the
/// grid can be built from an array instead of one hand-written tile per stat
/// (which is what let one tile drift out of sync with the others before).
struct HomeStatItem: Identifiable {
    let id: String
    let title: LocalizedStringKey
    let value: Int
    let symbol: String
    let gradient: [Color]
    let route: HomeStatRoute?
}

enum HomeStatRoute: Hashable {
    case practice
    case cardList(deckID: UUID)
}
