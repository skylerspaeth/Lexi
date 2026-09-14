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

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .dueNow: AppStrings.nowTitle
        case .laterToday: AppStrings.laterTodayTitle
        case .streak: AppStrings.streakTitle
        case .totalCards: AppStrings.totalTitle
        }
    }

    var symbol: String {
        switch self {
        case .dueNow: "bolt.circle.fill"
        case .laterToday: "clock.fill"
        case .streak: "flame.fill"
        case .totalCards: "tray.full.fill"
        }
    }

    var gradient: [Color] {
        switch self {
        case .dueNow: StatTile.greenGradient
        case .laterToday: StatTile.orangeGradient
        case .streak: StatTile.redGradient
        case .totalCards: StatTile.blueGradient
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
