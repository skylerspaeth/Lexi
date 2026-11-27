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
        #expect(state().status == .syncing)
        #expect(state([start(.setup)]).status == .syncing)
    }

    @Test func isUpToDateOnceEverythingFinishedWell() {
        let setup = start(.setup)
        let export = start(.export)
        #expect(state([setup, finish(setup), export, finish(export)]).status == .synced)
    }

    @Test func isSyncingWhileAnOperationIsRunning() {
        let setup = start(.setup)
        let export = start(.export)
        #expect(state([setup, finish(setup), export]).status == .syncing)
    }

    @Test func overlappingOperationsOfOneKindAreTrackedSeparately() {
        let first = start(.export)
        let second = start(.export)
        #expect(state([first, second, finish(first)]).status == .syncing)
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
        #expect(state([failed, finish(failed, failure: .other), retry]).status == .syncing)
    }

    @Test func everyStatusHasATitleAndSentences() {
        let statuses: [SyncStatus] = [.synced, .syncing, .waiting, .unavailable, .issue(.storageFull), .issue(.other)]
        for status in statuses {
            #expect(!status.title.isEmpty)
            #expect(!status.title.hasPrefix("syncStatus."), "\(status) has no localized title")
            if let detail = status.detail {
                #expect(!detail.hasPrefix("syncStatus."), "\(status) has no localized detail")
            }
        }
        #expect(SyncStatus.synced.detail == nil)
        #expect(SyncStatus.syncing.detail == nil)
        #expect(SyncStatus.unavailable.detail != nil)
    }

    // MARK: - First run

    @Test func aFreshDeviceWaitsForItsFirstImportOnlyWhenOneIsComing() {
        // Not known yet whether there is an account.
        #expect(!state(account: .unknown).isSettledForFirstRun)
        // An account and a connection: the data is on its way.
        #expect(!state(account: .available).isSettledForFirstRun)
        let setup = start(.setup)
        #expect(!state([setup, finish(setup)]).isSettledForFirstRun)
        // Nothing is coming.
        #expect(state(account: .unavailable).isSettledForFirstRun)
        #expect(state(isOnline: false).isSettledForFirstRun)
    }

    @Test func aFinishedImportSettlesItWhateverItsOutcome() {
        let succeeded = start(.import)
        #expect(state([succeeded, finish(succeeded)]).isSettledForFirstRun)
        let failed = start(.import)
        #expect(state([failed, finish(failed, failure: .other)]).isSettledForFirstRun)
        // An import still running is not an import done.
        #expect(!state([start(.import)]).isSettledForFirstRun)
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
