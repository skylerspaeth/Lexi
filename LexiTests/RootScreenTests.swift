//
//  RootScreenTests.swift
//  LexiTests
//
//  Which screen fills the app at launch and as decks and iCloud's answers
//  arrive.
//

import Testing
@testable import Lexi_Languages

struct RootScreenTests {
    private typealias Facts = RootScreen.Facts

    private let empty = Facts()
    private let deckHere = Facts(hasLiveDeck: true, hasDeck: true)
    private let onlyDeletedDecks = Facts(hasDeck: true)

    private func changed(_ facts: Facts, _ change: (inout Facts) -> Void) -> Facts {
        var facts = facts
        change(&facts)
        return facts
    }

    @Test func launchDependsOnWhatIsOnTheDevice() {
        #expect(RootScreen.next(after: nil, deckHere) == .tabs)
        #expect(RootScreen.next(after: nil, onlyDeletedDecks) == .setup)
        #expect(RootScreen.next(after: nil, empty) == .welcome)
    }

    @Test func anEmptyDeviceShowsWelcomeEvenOfflineOrBeforeICloudAnswers() {
        #expect(RootScreen.next(after: nil, changed(empty) { $0.isOnline = false }) == .welcome)
        #expect(RootScreen.next(after: .welcome, empty) == .welcome)
    }

    @Test func aReturningUserLeavesWelcomeAsSoonAsICloudAnswers() {
        #expect(RootScreen.next(after: .welcome, changed(empty) { $0.isInCloud = true }) == .fetching)
        // Someone already past welcome once is not sent to wait again.
        #expect(RootScreen.next(after: .setup, changed(empty) { $0.isInCloud = true }) == .setup)
    }

    @Test(arguments: [RootScreen.welcome, .setup])
    func decksArrivingBeforeSetupStartsTakeOver(from screen: RootScreen) {
        #expect(RootScreen.next(after: screen, deckHere) == .tabs)
        #expect(RootScreen.next(after: screen, changed(deckHere) { $0.isImporting = true }) == .fetching)
    }

    @Test(arguments: [RootScreen.welcome, .setup])
    func startedSetupIsNeverInterrupted(on screen: RootScreen) {
        let arrived = changed(deckHere) { $0.hasStartedSetup = true }
        #expect(RootScreen.next(after: screen, arrived) == screen)
        #expect(RootScreen.offersArrivedDecks(on: screen, arrived))
        #expect(!RootScreen.offersArrivedDecks(on: screen, changed(empty) { $0.hasStartedSetup = true }))
        // Before it starts, nothing needs asking: the app just moves.
        #expect(!RootScreen.offersArrivedDecks(on: screen, deckHere))
    }

    @Test func anAnswerFromICloudIsOfferedToSomeoneWhoPassedWelcomeFirst() {
        let found = changed(empty) { $0.isInCloud = true; $0.hasStartedSetup = true }
        #expect(RootScreen.next(after: .welcome, found) == .welcome)
        #expect(RootScreen.offersArrivedDecks(on: .welcome, found))
        // After choosing not to wait, only decks that are really here are offered.
        #expect(!RootScreen.offersArrivedDecks(on: .setup, found))
        #expect(!RootScreen.offersArrivedDecks(on: .tabs, changed(deckHere) { $0.hasStartedSetup = true }))
    }

    @Test func fetchingLastsUntilADeckIsHereAndTheDownloadIsDone() {
        #expect(RootScreen.next(after: .fetching, empty) == .fetching)
        #expect(RootScreen.next(after: .fetching, changed(empty) { $0.isImporting = true }) == .fetching)
        #expect(RootScreen.next(after: .fetching, changed(deckHere) { $0.isImporting = true }) == .fetching)
        #expect(RootScreen.next(after: .fetching, deckHere) == .tabs)
    }

    @Test func fetchingOnlyDeletedDecksEndsInSetup() {
        #expect(RootScreen.next(after: .fetching, changed(onlyDeletedDecks) { $0.isImporting = true }) == .fetching)
        #expect(RootScreen.next(after: .fetching, onlyDeletedDecks) == .setup)
    }

    @Test func goingOfflineEndsFetching() {
        #expect(RootScreen.next(after: .fetching, changed(empty) { $0.isOnline = false }) == .setup)
        let partly = changed(deckHere) { $0.isOnline = false; $0.isImporting = true }
        #expect(RootScreen.next(after: .fetching, partly) == .tabs)
    }

    @Test func notWaitingGoesToWhateverIsReady() {
        #expect(RootScreen.afterFetching(empty) == .setup)
        #expect(RootScreen.afterFetching(deckHere) == .tabs)
    }

    @Test func deletingTheLastDeckReturnsToSetup() {
        #expect(RootScreen.next(after: .tabs, deckHere) == .tabs)
        #expect(RootScreen.next(after: .tabs, onlyDeletedDecks) == .setup)
        // Whatever iCloud said at launch.
        #expect(RootScreen.next(after: .setup, changed(onlyDeletedDecks) { $0.isInCloud = true }) == .setup)
    }
}
