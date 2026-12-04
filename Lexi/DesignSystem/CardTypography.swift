//
//  CardTypography.swift
//  Lexi
//

import Foundation

enum CardTypography {
    nonisolated static let primaryDefaultSize: Double = 32
    nonisolated static let secondaryDefaultSize: Double = 23

    /// Shared range for both the primary and secondary sliders, so that identical
    /// slider positions always produce identical font sizes.
    static let sizeRange: ClosedRange<Double> = 10...50
}
