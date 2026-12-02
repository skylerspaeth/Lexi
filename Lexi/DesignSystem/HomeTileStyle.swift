//
//  HomeTileStyle.swift
//  Lexi
//
//  How the home screen's stat tiles are drawn. Saved in `AppSettings.homeTileStyle`
//  as its raw value, and handed to `StatTile` through the environment.
//

import SwiftUI

enum HomeTileStyle: String, CaseIterable, Identifiable {
    /// Bright gradient tiles with white text, on glass. The original look.
    case glass
    /// A neutral tile with the color on the icon only.
    case icon
    /// A neutral tile with the color on the icon, number and label.
    case iconAndText
    /// A neutral tile with the icon in a small badge filled with the gradient.
    case badge

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .glass: "tileStyle.glass.title"
        case .icon: "tileStyle.icon.title"
        case .iconAndText: "tileStyle.iconAndText.title"
        case .badge: "tileStyle.badge.title"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .glass: "tileStyle.glass.detail"
        case .icon: "tileStyle.icon.detail"
        case .iconAndText: "tileStyle.iconAndText.detail"
        case .badge: "tileStyle.badge.detail"
        }
    }

    /// The style the settings name, or the original one if there are none yet.
    static func current(in settings: [AppSettings]) -> HomeTileStyle {
        let record = settings.min { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        return record.flatMap { HomeTileStyle(rawValue: $0.homeTileStyle) } ?? .glass
    }
}

private struct HomeTileStyleKey: EnvironmentKey {
    static let defaultValue = HomeTileStyle.glass
}

extension EnvironmentValues {
    var homeTileStyle: HomeTileStyle {
        get { self[HomeTileStyleKey.self] }
        set { self[HomeTileStyleKey.self] = newValue }
    }
}
