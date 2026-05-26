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
            "Not configured"
        case .disabled:
            "Off"
        case .waiting:
            "Waiting"
        case .syncing:
            "Syncing"
        case .synced:
            "Up to date"
        case .issue:
            "Issue"
        }
    }
}

nonisolated struct SyncStatusProvider {
    var status: SyncStatus {
        .unavailable
    }
}
