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
    case syncing(SyncDirection)
    case waiting
    case unavailable
    case issue(SyncIssue)

    var title: String {
        switch self {
        case .synced:
            AppStrings.localized("syncStatus.synced.title")
        case .syncing(.both):
            AppStrings.localized("syncStatus.syncing.title")
        case .syncing(.upload):
            AppStrings.localized("syncStatus.uploading.title")
        case .syncing(.download):
            AppStrings.localized("syncStatus.downloading.title")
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

/// Which way changes are moving. CloudKit reports no counts or progress, only
/// which kind of operation is running, so this is as specific as it gets.
nonisolated enum SyncDirection: Equatable, Sendable {
    /// Both ways, setting up, or not known yet.
    case both
    case upload
    case download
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
    private var inFlight: [UUID: SyncEvent.Kind] = [:]
    /// Each kind of operation's last failure; a later success clears it.
    private var failures: [SyncEvent.Kind: SyncFailure] = [:]
    private var hasFinishedAnything = false

    mutating func apply(_ event: SyncEvent) {
        guard event.isFinished else {
            inFlight[event.id] = event.kind
            return
        }
        inFlight[event.id] = nil
        failures[event.kind] = event.failure
        hasFinishedAnything = true
    }

    /// Whether other devices' data is being downloaded right now.
    var isImporting: Bool { inFlight.values.contains(.import) }

    private var direction: SyncDirection {
        switch Set(inFlight.values) {
        case [.export]: .upload
        case [.import]: .download
        default: .both
        }
    }

    var status: SyncStatus {
        if account == .unavailable || failures.values.contains(.signedOut) { return .unavailable }
        if !isOnline { return .waiting }
        // Nothing has finished yet, so there is nothing to report but work.
        if !inFlight.isEmpty || !hasFinishedAnything { return .syncing(direction) }
        if failures.values.contains(.storageFull) { return .issue(.storageFull) }
        if failures.values.contains(.unreachable) { return .waiting }
        return failures.isEmpty ? .synced : .issue(.other)
    }
}
