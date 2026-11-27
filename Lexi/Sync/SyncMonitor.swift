//
//  SyncMonitor.swift
//  Lexi
//
//  SwiftData mirrors to CloudKit by itself and has no API to ask how that is
//  going. Core Data, which it runs on, posts a notification for every setup,
//  import and export; with the iCloud account and the network, that is all the
//  information there is. `SyncMonitor` only collects it into a `SyncState`;
//  working out what it means is `SyncState`'s job.
//

import CloudKit
import CoreData
import Network
import Observation
import OSLog

@MainActor
@Observable
final class SyncMonitor {
    private(set) var state = SyncState()
    /// Goes up each time changes from other devices finish merging in.
    private(set) var importGeneration = 0

    var status: SyncStatus { state.status }
    var isSettledForFirstRun: Bool { state.isSettledForFirstRun }

    @ObservationIgnored private let container: CKContainer
    @ObservationIgnored private let log = Logger(subsystem: "net.skyspa.Lexi", category: "sync")

    /// Starts listening at once, so nothing is missed. It lives as long as the app does.
    init(containerID: String = LexiModelContainer.cloudKitContainerID) {
        container = CKContainer(identifier: containerID)

        // Hops to the main thread itself: with `queue: .main` Core Data would
        // wait for it, which deadlocks while the main thread waits on Core
        // Data (as when initializing the CloudKit schema). The main queue
        // keeps the events in order.
        NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: nil
        ) { [weak self] notification in
            guard let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                    as? NSPersistentCloudKitContainer.Event else { return }
            let summary = SyncEvent(event)
            DispatchQueue.main.async { self?.apply(summary) }
        }
        NotificationCenter.default.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshAccount() }
        }
        refreshAccount()

        Task { [weak self] in
            for await path in NWPathMonitor() {
                guard let self else { return }
                state.isOnline = path.status == .satisfied
            }
        }
    }

    private func apply(_ event: SyncEvent) {
        state.apply(event)
        log.info("\(String(describing: event.kind)) \(event.isFinished ? "finished" : "started") \(String(describing: event.failure)) -> \(String(describing: self.status))")
        if event.kind == .import, event.isFinished, event.failure == nil {
            importGeneration += 1
        }
    }

    private func refreshAccount() {
        Task {
            let status = try? await container.accountStatus()
            state.account = switch status {
            case .available: .available
            case .noAccount, .restricted: .unavailable
            default: .unknown
            }
        }
    }
}

extension SyncEvent {
    init(_ event: NSPersistentCloudKitContainer.Event) {
        id = event.identifier
        kind = switch event.type {
        case .import: .import
        case .export: .export
        default: .setup
        }
        isFinished = event.endDate != nil
        failure = isFinished && !event.succeeded ? event.error.map(SyncFailure.init) ?? .other : nil
    }
}
