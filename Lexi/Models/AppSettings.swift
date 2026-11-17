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
    /// Plays a card's recording automatically when it's first shown during
    /// practice. Off by default — auto-play sounds even with the phone
    /// silenced (§12/§30 of the audio plan), so it's opt-in.
    var autoPlaysAudio: Bool = false
    /// The hour (0-23, local time) a new day starts at when the scheduler counts
    /// the days between reviews, like Anki's "next day starts at". Changing it
    /// rewrites nothing: reviews are stored as exact instants.
    var dayStartHour: Int = FSRSSchedulerService.defaultDayStartHour
    var primaryCardFontSize: Double = CardTypography.primaryDefaultSize
    var secondaryCardFontSize: Double = CardTypography.secondaryDefaultSize
    /// Raw values of the home screen's visible stat pills, in display order.
    /// Only meaningful once `hasCustomizedHomeStats` is true — until then the
    /// home screen falls back to its built-in default order. Kept as plain
    /// strings here (rather than the `HomeStatKind` enum) so the persistence
    /// layer doesn't depend on a Features-layer type.
    var homeStatOrder: [String] = []
    /// Whether the user has ever saved the home screen stat editor. Needed
    /// because an empty `homeStatOrder` is itself a valid, intentional
    /// choice (the user removed every stat) — without this flag we couldn't
    /// tell that apart from "never customized, use the default order".
    var hasCustomizedHomeStats: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(
        id: UUID = UUID(),
        activeDeckID: UUID? = nil,
        isICloudSyncEnabled: Bool = false,
        isDebugModeEnabled: Bool = false,
        showsFrontTextOnCardBack: Bool = false,
        autoPlaysAudio: Bool = false,
        dayStartHour: Int = FSRSSchedulerService.defaultDayStartHour,
        primaryCardFontSize: Double = CardTypography.primaryDefaultSize,
        secondaryCardFontSize: Double = CardTypography.secondaryDefaultSize,
        homeStatOrder: [String] = [],
        hasCustomizedHomeStats: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.activeDeckID = activeDeckID
        self.isICloudSyncEnabled = isICloudSyncEnabled
        self.isDebugModeEnabled = isDebugModeEnabled
        self.showsFrontTextOnCardBack = showsFrontTextOnCardBack
        self.autoPlaysAudio = autoPlaysAudio
        self.dayStartHour = dayStartHour
        self.primaryCardFontSize = primaryCardFontSize
        self.secondaryCardFontSize = secondaryCardFontSize
        self.homeStatOrder = homeStatOrder
        self.hasCustomizedHomeStats = hasCustomizedHomeStats
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
