//
//  HomeStatKind.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/14/26.
//

import SwiftUI

/// The fixed catalog of stat pills the home screen can show. This is the
/// stable identity persisted in `AppSettings.homeStatOrder` — the live value
/// (a count) is computed separately per kind in `HomeStatItem`.
enum HomeStatKind: String, CaseIterable, Identifiable, Codable {
    case dueNow
    case laterToday
    case streak
    case totalCards
    case cardsStudied
    case newCards
    case deckCompletion
    case timeToday
    case timeWeek
    case timeAllTime
    case totalDecks
    case totalCardsAllDecks
    case totalReviews
    case timeAllDecks

    var id: String { rawValue }

    /// Whether the value covers the whole app rather than the active deck.
    /// Decides which section of the stats page the stat belongs to.
    var isAppWide: Bool {
        switch self {
        case .streak, .totalDecks, .totalCardsAllDecks, .totalReviews, .timeAllDecks: true
        case .dueNow, .laterToday, .totalCards, .cardsStudied, .newCards, .deckCompletion,
             .timeToday, .timeWeek, .timeAllTime: false
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .dueNow: AppStrings.nowTitle
        case .laterToday: AppStrings.laterTodayTitle
        case .streak: AppStrings.streakTitle
        case .totalCards: AppStrings.totalTitle
        case .cardsStudied: AppStrings.cardsStudiedTitle
        case .newCards: AppStrings.newCardsTitle
        case .deckCompletion: AppStrings.deckCompletionTitle
        case .timeToday: AppStrings.timeTodayTitle
        case .timeWeek: AppStrings.timeWeekTitle
        case .timeAllTime: AppStrings.timeAllTimeTitle
        case .totalDecks: AppStrings.totalDecksTitle
        case .totalCardsAllDecks: AppStrings.totalCardsAllDecksTitle
        case .totalReviews: AppStrings.totalReviewsTitle
        case .timeAllDecks: AppStrings.timeAllDecksTitle
        }
    }

    var symbol: String {
        switch self {
        case .dueNow: "bolt.circle.fill"
        case .laterToday: "clock.fill"
        case .streak: "flame.fill"
        case .totalCards: "tray.full.fill"
        case .cardsStudied: "graduationcap.fill"
        case .newCards: "sparkles"
        case .deckCompletion: "chart.pie.fill"
        case .timeToday: "timer"
        case .timeWeek: "calendar.badge.clock"
        case .timeAllTime: "infinity"
        case .totalDecks: "square.stack.3d.up.fill"
        case .totalCardsAllDecks: "tray.2.fill"
        case .totalReviews: "checkmark.circle.fill"
        case .timeAllDecks: "hourglass"
        }
    }

    var gradient: [Color] {
        switch self {
        case .dueNow: StatTile.greenGradient
        case .laterToday: StatTile.pinkGradient
        case .streak: StatTile.fireGradient
        case .totalCards: StatTile.blueGradient
        case .cardsStudied: StatTile.maroonGradient
        case .newCards: StatTile.violetGradient
        case .deckCompletion: StatTile.tealGradient
        case .timeToday: StatTile.indigoLightGradient
        case .timeWeek: StatTile.indigoMediumGradient
        case .timeAllTime: StatTile.indigoDarkGradient
        case .totalDecks: StatTile.redGradient
        case .totalCardsAllDecks: StatTile.blueGradient
        case .totalReviews: StatTile.greenGradient
        case .timeAllDecks: StatTile.indigoDarkGradient
        }
    }

    var valueStyle: HomeStatValueStyle {
        switch self {
        case .deckCompletion: .percentage
        case .timeToday, .timeWeek, .timeAllTime, .timeAllDecks: .durationMinutes
        case .dueNow, .laterToday, .streak, .totalCards, .cardsStudied, .newCards,
             .totalDecks, .totalCardsAllDecks, .totalReviews: .count
        }
    }

    static let defaultOrder: [HomeStatKind] = [.dueNow, .laterToday, .streak, .totalCards]

    /// The home screen grid is always 2 columns; this caps how many rows
    /// that can grow to.
    static let maxVisibleCount = 6

    /// Decodes a persisted list of raw values, dropping anything no longer
    /// recognized. An empty result is a legitimate outcome — the user may
    /// have intentionally cleared every stat — so no fallback happens here;
    /// see `AppSettings.hasCustomizedHomeStats` for the "never customized"
    /// case, which is handled separately.
    static func order(from rawValues: [String]) -> [HomeStatKind] {
        rawValues.compactMap(HomeStatKind.init(rawValue:))
    }
}
