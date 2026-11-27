//
//  SyncStatus.swift
//  Lexi
//
//  Created by Skyler Spaeth on 5/26/26.
//
//  What sync is doing, worked out from what CloudKit reports. Everything here is
//  plain values so it can be tested without CloudKit; `SyncMonitor` feeds it.
//

import CloudKit
import Foundation

/// What Settings tells the user about sync (CLAUDE.md §5).
nonisolated enum SyncStatus: Equatable, Sendable {
    case synced
    case syncing
    case waiting
    case unavailable
    case issue(SyncIssue)

    var title: String {
        switch self {
        case .synced:
            AppStrings.localized("syncStatus.synced.title")
        case .syncing:
            AppStrings.localized("syncStatus.syncing.title")
        case .waiting:
            AppStrings.localized("syncStatus.waiting.title")
        case .unavailable:
            AppStrings.localized("syncStatus.unavailable.title")
        case .issue:
            AppStrings.localized("syncStatus.issue.title")
        }
    }

    /// A sentence explaining what the user can do about it, if anything.
    var detail: String? {
        switch self {
        case .synced, .syncing:
            nil
        case .waiting:
            AppStrings.localized("syncStatus.waiting.detail")
        case .unavailable:
            AppStrings.localized("syncStatus.unavailable.detail")
        case .issue(.storageFull):
            AppStrings.localized("syncStatus.storageFull.detail")
        case .issue(.other):
            AppStrings.localized("syncStatus.issue.detail")
        }
    }
}

nonisolated enum SyncIssue: Equatable, Sendable {
    case storageFull
    case other
}

/// Why a CloudKit operation failed, as far as the user is concerned.
nonisolated enum SyncFailure: Equatable, Sendable {
    /// Not signed in to iCloud, or not allowed to use it.
    case signedOut
    /// No network, or iCloud is not ready yet. CloudKit retries on its own.
    case unreachable
    case storageFull
    case other

    init(_ error: Error) {
        guard let cloudKitError = error as? CKError else {
            // Core Data wraps the CloudKit error in its own.
            if let underlying = (error as NSError).userInfo[NSUnderlyingErrorKey] as? Error {
                self.init(underlying)
            } else {
                self = .other
            }
            return
        }

        switch cloudKitError.code {
        case .notAuthenticated, .managedAccountRestricted:
            self = .signedOut
        case .networkUnavailable, .networkFailure, .accountTemporarilyUnavailable:
            self = .unreachable
        case .quotaExceeded:
            self = .storageFull
        case .partialFailure:
            // One record failing is reported on the batch; the cause is in the parts.
            let causes = (cloudKitError.partialErrorsByItemID ?? [:]).values.map(SyncFailure.init)
            self = [.storageFull, .signedOut, .unreachable].first(where: causes.contains) ?? .other
        default:
            self = .other
        }
    }
}

nonisolated enum SyncAccount: Equatable, Sendable {
    /// Not asked yet, or iCloud cannot say.
    case unknown
    case available
    /// No account, or one that may not use iCloud.
    case unavailable
}

/// One CloudKit operation (set up, import or export) starting or finishing.
nonisolated struct SyncEvent: Equatable, Sendable {
    enum Kind: Hashable, Sendable {
        case setup
        case `import`
        case export
    }

    var id: UUID
    var kind: Kind
    var isFinished: Bool
    /// Set only on a finished operation that did not succeed.
    var failure: SyncFailure?
}

nonisolated struct SyncState: Equatable, Sendable {
    var account = SyncAccount.unknown
    var isOnline = true
    private var inFlight: Set<UUID> = []
    /// Each kind of operation's last failure; a later success clears it.
    private var failures: [SyncEvent.Kind: SyncFailure] = [:]
    private var hasFinishedAnything = false
    private var hasFinishedAnImport = false

    mutating func apply(_ event: SyncEvent) {
        guard event.isFinished else {
            inFlight.insert(event.id)
            return
        }
        inFlight.remove(event.id)
        failures[event.kind] = event.failure
        hasFinishedAnything = true
        hasFinishedAnImport = hasFinishedAnImport || event.kind == .import
    }

    var status: SyncStatus {
        if account == .unavailable || failures.values.contains(.signedOut) { return .unavailable }
        if !isOnline { return .waiting }
        // Nothing has finished yet, so there is nothing to report but work.
        if !inFlight.isEmpty || !hasFinishedAnything { return .syncing }
        if failures.values.contains(.storageFull) { return .issue(.storageFull) }
        if failures.values.contains(.unreachable) { return .waiting }
        return failures.isEmpty ? .synced : .issue(.other)
    }

    /// Whether a device with an empty store may now create its starting data. A
    /// second device would otherwise make its own default deck before the
    /// first one's arrives. It never waits when nothing is coming: signed out,
    /// offline, or the first import already done.
    var isSettledForFirstRun: Bool {
        account != .unknown && (account == .unavailable || !isOnline || hasFinishedAnImport)
    }
}
