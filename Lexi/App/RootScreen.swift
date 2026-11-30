//
//  RootScreen.swift
//  Lexi
//
//  Which screen fills the app (CLAUDE.md §9), worked out from plain values so
//  it can be tested without views or CloudKit; `ContentView` feeds it.
//

nonisolated enum RootScreen: Equatable {
    /// The deck wizard, opening on its welcome page.
    case welcome
    /// The deck wizard without it, for someone who has had a deck or has been past it.
    case setup
    /// Waiting for the user's decks to download from iCloud.
    case fetching
    case tabs

    struct Facts: Equatable {
        var hasLiveDeck = false
        /// Deleted decks count: someone who has had one isn't new.
        var hasDeck = false
        var isImporting = false
        var isOnline = true
        /// iCloud has answered that the account already holds data.
        var isInCloud = false
        /// The user is past the wizard's first page, so nothing moves them without asking.
        var hasStartedSetup = false
    }

    /// The screen to show after `screen` (nil at launch).
    static func next(after screen: RootScreen?, _ facts: Facts) -> RootScreen {
        switch screen {
        case nil:
            facts.hasLiveDeck ? .tabs : facts.hasDeck ? .setup : .welcome
        case .tabs:
            facts.hasLiveDeck ? .tabs : .setup
        case .welcome, .setup:
            if facts.hasStartedSetup {
                screen!
            } else if facts.hasLiveDeck {
                facts.isImporting ? .fetching : .tabs
            } else if screen == .welcome && facts.isInCloud {
                .fetching
            } else {
                screen!
            }
        case .fetching:
            // Done once a download that brought decks has ended, even if they were all deleted ones.
            (facts.hasDeck && !facts.isImporting) || !facts.isOnline ? afterFetching(facts) : .fetching
        }
    }

    /// Where the user goes when they stop waiting for iCloud, or it is done.
    static func afterFetching(_ facts: Facts) -> RootScreen {
        facts.hasLiveDeck ? .tabs : .setup
    }

    /// Whether to tell someone in the middle of setup that their own decks have turned up.
    static func offersArrivedDecks(on screen: RootScreen, _ facts: Facts) -> Bool {
        switch screen {
        case .welcome: facts.hasStartedSetup && (facts.hasLiveDeck || facts.isInCloud)
        case .setup: facts.hasStartedSetup && facts.hasLiveDeck
        case .fetching, .tabs: false
        }
    }
}
