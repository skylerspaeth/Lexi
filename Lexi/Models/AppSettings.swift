//
//  AppSettings.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

import Foundation
import SwiftData

@Model
final class AppSettings {
    var id: UUID = UUID()
    var activeDeckID: UUID?
    var isICloudSyncEnabled: Bool = false
    var isDebugModeEnabled: Bool = false
    var showsFrontTextOnCardBack: Bool = false
    var primaryCardFontSize: Double = CardTypography.primaryDefaultSize
    var secondaryCardFontSize: Double = CardTypography.secondaryDefaultSize
    /// Raw values of the home screen's visible stat pills, in display order.
    /// Empty means "not yet customized" — the home screen falls back to its
    /// built-in default order. Kept as plain strings here (rather than the
    /// `HomeStatKind` enum) so the persistence layer doesn't depend on a
    /// Features-layer type.
    var homeStatOrder: [String] = []
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(
        id: UUID = UUID(),
        activeDeckID: UUID? = nil,
        isICloudSyncEnabled: Bool = false,
        isDebugModeEnabled: Bool = false,
        showsFrontTextOnCardBack: Bool = false,
        primaryCardFontSize: Double = CardTypography.primaryDefaultSize,
        secondaryCardFontSize: Double = CardTypography.secondaryDefaultSize,
        homeStatOrder: [String] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.activeDeckID = activeDeckID
        self.isICloudSyncEnabled = isICloudSyncEnabled
        self.isDebugModeEnabled = isDebugModeEnabled
        self.showsFrontTextOnCardBack = showsFrontTextOnCardBack
        self.primaryCardFontSize = primaryCardFontSize
        self.secondaryCardFontSize = secondaryCardFontSize
        self.homeStatOrder = homeStatOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
