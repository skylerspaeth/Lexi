//
//  SyncStatus.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//

nonisolated enum SyncStatus: String, CaseIterable, Sendable {
    case unavailable
    case disabled
    case waiting
    case syncing
    case synced
    case issue

    var title: String {
        switch self {
        case .unavailable:
            AppStrings.localized("syncStatus.unavailable.title")
        case .disabled:
            AppStrings.localized("syncStatus.disabled.title")
        case .waiting:
            AppStrings.localized("syncStatus.waiting.title")
        case .syncing:
            AppStrings.localized("syncStatus.syncing.title")
        case .synced:
            AppStrings.localized("syncStatus.synced.title")
        case .issue:
            AppStrings.localized("syncStatus.issue.title")
        }
    }
}

nonisolated struct SyncStatusProvider {
    var status: SyncStatus {
        .unavailable
    }
}
