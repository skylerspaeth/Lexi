//
//  StatTile.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/13/26.
//

import SwiftUI

/// How a tile's raw `Int` value should be rendered. Kept separate from the
/// value itself so `HomeStatKind` stays the single source of truth for a
/// stat's presentation, same as it already is for `symbol`/`gradient`.
enum HomeStatValueStyle {
    /// A plain count, k-suffixed above 1000 (e.g. "132", "12.5k").
    case count
    /// A 0-100 value shown with a trailing "%".
    case percentage
    /// A value in whole minutes, shown as "45m" or "2h 15m".
    case durationMinutes
}

struct StatTile: View {
    var title: LocalizedStringKey
    var value: Int
    var symbol: String
    var gradient: [Color]
    var valueStyle: HomeStatValueStyle = .count
    /// Whether the glass reacts to touches.
    var isInteractive = true

    /// The tile's outer padding. Internal (not private) so other home
    /// screen views — like the "add stat" placeholder — can match this
    /// tile's layout rhythm exactly instead of guessing at magic numbers.
    static let contentSpacing: CGFloat = 16

    /// The gap between the number/icon row and the label below it.
    static let labelGap: CGFloat = 12

    /// Every icon is boxed to this same size, since different SF Symbols
    /// (e.g. "tray.full.fill" vs "flame.fill") have different natural glyph
    /// heights at the same font — without this, each tile's height would
    /// vary slightly depending on which symbol it happens to show.
    static let iconSlotSize: CGFloat = 24

    var body: some View {
        // The icon and number are overlaid on top of an invisible layout
        // skeleton (a hidden icon + the label) so the label's position is
        // driven by the icon's fixed slot height, not the taller number's
        // height or the particular symbol's natural glyph bounds.
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: Self.labelGap) {
                Color.clear
                    .frame(width: Self.iconSlotSize, height: Self.iconSlotSize)

                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .allowsTightening(true)
                    .minimumScaleFactor(0.6)
            }

            Image(systemName: symbol)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: Self.iconSlotSize, height: Self.iconSlotSize)
                .frame(maxWidth: .infinity, alignment: .trailing)

            Text(Self.formattedValue(value, style: valueStyle))
                .font(.system(size: Self.iconSlotSize, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .offset(y: -2)
        }
        .padding(Self.contentSpacing)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        // The gradient is ordinary view content, drawn on top of the glass,
        // so it keeps its color even where the system drops glass styling
        // (e.g. the app switcher). The glass supplies the border and the
        // interactive press scale, same as `HomeActionButton`.
        .background(
            LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing),
            in: .rect(cornerRadius: 24)
        )
        .glassEffect(.regular.interactive(isInteractive), in: .rect(cornerRadius: 24))
        .contentShape(.rect(cornerRadius: 24, style: .continuous))
    }

    static func formattedValue(_ value: Int, style: HomeStatValueStyle) -> String {
        switch style {
        case .count:
            formattedCount(value)
        case .percentage:
            "\(value)%"
        case .durationMinutes:
            formattedDuration(minutes: value)
        }
    }

    static func formattedCount(_ count: Int) -> String {
        guard count >= 1000 else { return "\(count)" }

        let thousands = Double(count) / 1000
        let decimals = thousands < 10 ? 1 : 0
        return AppStrings.shortThousands(thousands.formatted(.number.precision(.fractionLength(0...decimals))))
    }

    static func formattedDuration(minutes: Int) -> String {
        guard minutes >= 60 else { return AppStrings.shortMinutes(minutes) }

        let hours = minutes / 60
        let remainingMinutes = minutes % 60
        guard remainingMinutes > 0 else { return AppStrings.shortHours(hours) }
        return AppStrings.shortHoursAndMinutes(hours: hours, minutes: remainingMinutes)
    }
}

#Preview {
    Grid(horizontalSpacing: 12, verticalSpacing: 12) {
        GridRow {
            StatTile(title: "Now", value: 8, symbol: "bolt.circle.fill", gradient: StatTile.greenGradient)
            StatTile(title: "Later Today", value: 12500, symbol: "clock.fill", gradient: StatTile.pinkGradient)
        }
        GridRow {
            StatTile(title: "Total", value: 132, symbol: "tray.full.fill", gradient: StatTile.blueGradient)
            StatTile(title: "Streak", value: 24, symbol: "flame.fill", gradient: StatTile.fireGradient)
        }
    }
    .padding()
}

extension StatTile {
    static let greenGradient: [Color] = [
        Color(red: 0.48, green: 0.87, blue: 0.53),
        Color(red: 0.14, green: 0.59, blue: 0.33)
    ]

    static let blueGradient: [Color] = [
        Color(red: 0.48, green: 0.76, blue: 1.00),
        Color(red: 0.19, green: 0.43, blue: 0.95)
    ]

    static let redGradient: [Color] = [
        Color(red: 1.00, green: 0.57, blue: 0.41),
        Color(red: 0.87, green: 0.18, blue: 0.25)
    ]

    /// Streak — a flame-colored gradient (yellow through orange) to match
    /// the "flame.fill" icon, instead of the plain red used elsewhere.
    static let fireGradient: [Color] = [
        Color(red: 1.00, green: 0.80, blue: 0.20),
        Color(red: 0.85, green: 0.16, blue: 0.10)
    ]

    /// Deck completion — a "confirmed/verified" teal, paired with the
    /// pie-chart icon to read as "progress toward a whole".
    static let tealGradient: [Color] = [
        Color(red: 0.40, green: 0.85, blue: 0.80),
        Color(red: 0.05, green: 0.50, blue: 0.55)
    ]

    /// Cards studied — a deep maroon, distinct from the bright fire/coral
    /// hues elsewhere on the home screen.
    static let maroonGradient: [Color] = [
        Color(red: 0.56, green: 0.09, blue: 0.18),
        Color(red: 0.25, green: 0.03, blue: 0.09)
    ]

    /// New cards — violet reads as "fresh/unopened" and doesn't collide
    /// with any existing tile hue.
    static let violetGradient: [Color] = [
        Color(red: 0.72, green: 0.55, blue: 1.00),
        Color(red: 0.45, green: 0.15, blue: 0.75)
    ]

    static let pinkGradient: [Color] = [
        Color(red: 1.00, green: 0.55, blue: 0.75),
        Color(red: 0.80, green: 0.10, blue: 0.45)
    ]

    /// The three time-spent tiles share an indigo family — lightest for
    /// "today" and darkest for "all time" — so they read as one related
    /// group at a glance while their icons (timer / calendar / infinity)
    /// keep them individually distinguishable.
    static let indigoLightGradient: [Color] = [
        Color(red: 0.62, green: 0.62, blue: 1.00),
        Color(red: 0.32, green: 0.28, blue: 0.88)
    ]

    static let indigoMediumGradient: [Color] = [
        Color(red: 0.48, green: 0.48, blue: 0.92),
        Color(red: 0.24, green: 0.18, blue: 0.68)
    ]

    static let indigoDarkGradient: [Color] = [
        Color(red: 0.36, green: 0.38, blue: 0.68),
        Color(red: 0.10, green: 0.10, blue: 0.38)
    ]
}
