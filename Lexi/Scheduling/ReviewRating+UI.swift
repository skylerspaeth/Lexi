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

    var foregroundColor: Color {
        // Use adaptive primary text color for best contrast across light/dark modes.
        return .primary
    }
}
