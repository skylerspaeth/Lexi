//
//  SyncStatusTests.swift
//  LexiTests
//
//  What Settings says about sync, from the events CloudKit reports, the iCloud
//  account and the network. CloudKit cannot run in a test, so events are
//  written out by hand.
//

import Testing
import CloudKit
import Foundation
@testable import Lexi_Languages

struct SyncStatusTests {
    private func start(_ kind: SyncEvent.Kind, id: UUID = UUID()) -> SyncEvent {
        SyncEvent(id: id, kind: kind, isFinished: false, failure: nil)
    }

    private func finish(_ event: SyncEvent, failure: SyncFailure? = nil) -> SyncEvent {
        SyncEvent(id: event.id, kind: event.kind, isFinished: true, failure: failure)
    }

    private func state(account: SyncAccount = .available, isOnline: Bool = true, _ events: [SyncEvent] = []) -> SyncState {
        var state = SyncState()
        state.account = account
        state.isOnline = isOnline
        events.forEach { state.apply($0) }
        return state
    }

    // MARK: - Status

    @Test func isSyncingUntilSomethingHasFinished() {
        #expect(state().status == .syncing(.both))
        #expect(state([start(.setup)]).status == .syncing(.both))
    }

    @Test func isUpToDateOnceEverythingFinishedWell() {
        let setup = start(.setup)
        let export = start(.export)
        #expect(state([setup, finish(setup), export, finish(export)]).status == .synced)
    }

    @Test func isSyncingWhileAnOperationIsRunning() {
        let setup = start(.setup)
        let export = start(.export)
        #expect(state([setup, finish(setup), export]).status == .syncing(.upload))
    }

    @Test func saysWhichWayChangesAreMoving() {
        let setup = start(.setup)
        let export = start(.export)
        let imported = start(.import)
        #expect(state([setup, finish(setup), imported]).status == .syncing(.download))
        #expect(state([setup, finish(setup), imported, export]).status == .syncing(.both))
        #expect(state([setup, finish(setup), imported, export, finish(imported)]).status == .syncing(.upload))
    }

    @Test func overlappingOperationsOfOneKindAreTrackedSeparately() {
        let first = start(.export)
        let second = start(.export)
        #expect(state([first, second, finish(first)]).status == .syncing(.upload))
        #expect(state([first, second, finish(first), finish(second)]).status == .synced)
    }

    @Test func isUnavailableWithoutAnAccount() {
        #expect(state(account: .unavailable).status == .unavailable)
        // Whatever else is going on.
        let setup = start(.setup)
        #expect(state(account: .unavailable, [setup, finish(setup)]).status == .unavailable)
    }

    @Test func isUnavailableWhenCloudKitSaysNotSignedIn() {
        let setup = start(.setup)
        #expect(state([setup, finish(setup, failure: .signedOut)]).status == .unavailable)
    }

    @Test func isWaitingWhileOffline() {
        let setup = start(.setup)
        #expect(state(isOnline: false).status == .waiting)
        #expect(state(isOnline: false, [setup]).status == .waiting)
    }

    @Test func isWaitingWhenAnOperationFailedForWantOfAConnection() {
        let export = start(.export)
        #expect(state([export, finish(export, failure: .unreachable)]).status == .waiting)
    }

    @Test func aFullICloudIsAnErrorTheUserCanActOn() {
        let export = start(.export)
        #expect(state([export, finish(export, failure: .storageFull)]).status == .issue(.storageFull))
    }

    @Test func anyOtherFailureIsAnError() {
        let export = start(.export)
        #expect(state([export, finish(export, failure: .other)]).status == .issue(.other))
    }

    @Test func aLaterSuccessClearsAnEarlierFailureOfTheSameKind() {
        let failed = start(.export)
        let retried = start(.export)
        let afterRetry = state([failed, finish(failed, failure: .other), retried, finish(retried)])
        #expect(afterRetry.status == .synced)
    }

    @Test func aFailureStaysUntilItsKindSucceedsAgain() {
        let failed = start(.export)
        let imported = start(.import)
        let afterImport = state([failed, finish(failed, failure: .other), imported, finish(imported)])
        #expect(afterImport.status == .issue(.other))
    }

    @Test func aRetryInProgressShowsAsSyncing() {
        let failed = start(.export)
        let retry = start(.export)
        #expect(state([failed, finish(failed, failure: .other), retry]).status == .syncing(.upload))
    }

    @Test func everyStatusHasATitleAndSentences() {
        let statuses: [SyncStatus] = [.synced, .syncing(.both), .syncing(.upload), .syncing(.download), .waiting, .unavailable, .issue(.storageFull), .issue(.other)]
        for status in statuses {
            #expect(!status.title.isEmpty)
            #expect(!status.title.hasPrefix("syncStatus."), "\(status) has no localized title")
            if let detail = status.detail {
                #expect(!detail.hasPrefix("syncStatus."), "\(status) has no localized detail")
            }
        }
        #expect(SyncStatus.synced.detail == nil)
        #expect(SyncStatus.syncing(.both).detail == nil)
        #expect(SyncStatus.unavailable.detail != nil)
    }

    // MARK: - Downloading

    @Test func isImportingWhileAnyImportRuns() {
        let first = start(.import)
        let second = start(.import)
        #expect(!state().isImporting)
        #expect(!state([start(.export), start(.setup)]).isImporting)
        #expect(state([first]).isImporting)
        #expect(state([first, second, finish(first)]).isImporting)
        #expect(!state([first, finish(first, failure: .other)]).isImporting)
    }

    /// The names `CloudDataCheck` looks for are the ones Core Data mirrors to.
    @Test func theCloudCheckCountsEveryModelButSettings() {
        let mirrored = LexiModelContainer.modelTypes.map { "CD_\($0)" }.filter { $0 != "CD_AppSettings" }
        #expect(CloudDataCheck.userRecordTypes == Set(mirrored))
    }

    // MARK: - Failures

    @Test func classifiesCloudKitErrors() {
        #expect(SyncFailure(CKError(.notAuthenticated)) == .signedOut)
        #expect(SyncFailure(CKError(.managedAccountRestricted)) == .signedOut)
        #expect(SyncFailure(CKError(.networkUnavailable)) == .unreachable)
        #expect(SyncFailure(CKError(.networkFailure)) == .unreachable)
        #expect(SyncFailure(CKError(.accountTemporarilyUnavailable)) == .unreachable)
        #expect(SyncFailure(CKError(.quotaExceeded)) == .storageFull)
        #expect(SyncFailure(CKError(.internalError)) == .other)
        #expect(SyncFailure(CocoaError(.fileReadUnknown)) == .other)
    }

    @Test func findsTheCloudKitErrorInsideCoreDatasWrapper() {
        let wrapped = NSError(
            domain: NSCocoaErrorDomain,
            code: 134_400,
            userInfo: [NSUnderlyingErrorKey: CKError(.quotaExceeded) as NSError]
        )
        #expect(SyncFailure(wrapped) == .storageFull)
    }

    @Test func aBatchFailureIsJudgedByItsParts() {
        func partial(_ codes: [CKError.Code]) -> CKError {
            var parts: [AnyHashable: Error] = [:]
            for (index, code) in codes.enumerated() {
                parts[CKRecord.ID(recordName: "record-\(index)")] = CKError(code)
            }
            return CKError(.partialFailure, userInfo: [CKPartialErrorsByItemIDKey: parts])
        }

        #expect(SyncFailure(partial([.networkFailure, .quotaExceeded])) == .storageFull)
        #expect(SyncFailure(partial([.internalError, .networkFailure])) == .unreachable)
        #expect(SyncFailure(partial([.internalError])) == .other)
        #expect(SyncFailure(CKError(.partialFailure)) == .other)
    }
}
