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
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
