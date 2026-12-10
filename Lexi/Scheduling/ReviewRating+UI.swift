import SwiftUI

extension ReviewRating {
    var backgroundColor: Color {
        switch self {
        case .again:
            return Color.red.opacity(0.2)
        case .hard:
            return Color.orange.opacity(0.2)
        case .good:
            return Color.yellow.opacity(0.2)
        case .easy:
            return Color.green.opacity(0.2)
        }
    }

    /// The solid color behind `backgroundColor`, for highlighting the chosen one.
    var highlightColor: Color {
        switch self {
        case .again: .red
        case .hard: .orange
        case .good: .yellow
        case .easy: .green
        }
    }

    var foregroundColor: Color {
        // Use adaptive primary text color for best contrast across light/dark modes.
        return .primary
    }
}
