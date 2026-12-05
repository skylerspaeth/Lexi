//
//  SyncReconciler.swift
//  Lexi
//
//  SwiftData mirrors every record to CloudKit on its own, but it cannot enforce
//  unique values and resolves a concurrent edit by letting one whole record
//  win. This repairs what that leaves behind once other devices' changes have
//  merged in (CLAUDE.md §21, §27). It only ever uses information every device
//  has, with total orderings, so each device reaches the same result and they
//  converge instead of undoing one another.
//
//  Safe to run at any time: a pass over data that needs no repair changes
//  nothing and saves nothing.
//
//  Reading and replaying every review event is the slow part, so it runs off
//  the main thread; the repairs are made on the main context. A background
//  context's save would silently overwrite a rating made meanwhile (it does
//  not fail), so a rebuilt state is applied only if the state is still as it
//  was read, and otherwise left to the next pass.
//

import Foundation
import SwiftData

enum SyncReconciler {
    /// A card whose events hold reviews its state lacks: the state replayed
    /// from them, and what the state was when they were read.
    nonisolated struct Rebuild: Sendable {
        let cardID: UUID
        let deckID: UUID
        let readState: ReadState?
        let snapshot: ReviewStateSnapshot
    }

    nonisolated struct ReadState: Equatable, Sendable {
        let reps: Int
        let updatedAt: Date

        init(_ state: ReviewState) {
            reps = state.reps
            updatedAt = state.updatedAt
        }
    }

    /// Repairs the store and saves if anything changed. Returns whether it did.
    @MainActor
    @discardableResult
    static func reconcile(in context: ModelContext) async throws -> Bool {
        let dayStartHour = LexiDataService.canonicalSettings(try context.fetch(FetchDescriptor<AppSettings>()))?.dayStartHour
        let rebuilds = try await plannedRebuilds(
            in: context.container, dayStartHour: dayStartHour ?? FSRSSchedulerService.defaultDayStartHour
        )
        return try reconcile(in: context, rebuilds: rebuilds)
    }

    /// The repairs, given the rebuilds planned off the main thread.
    @MainActor
    @discardableResult
    static func reconcile(in context: ModelContext, rebuilds: [Rebuild]) throws -> Bool {
        let decks = try context.fetch(FetchDescriptor<Deck>())
        let cards = try context.fetch(FetchDescriptor<Card>())
        let allSettings = try context.fetch(FetchDescriptor<AppSettings>())

        let settings = LexiDataService.canonicalSettings(allSettings)
        // A deck set up before the account's older settings arrived stays the
        // active one: of the decks the rows name, the latest activated wins.
        let activeIDs = Set(allSettings.compactMap(\.activeDeckID))
        if allSettings.count > 1,
           let latest = LexiDataService.decksByRecentActivity(decks.filter { activeIDs.contains($0.id) }, activeDeckID: nil).first {
            settings?.activeDeckID = latest.id
        }
        for duplicate in allSettings where duplicate !== settings {
            context.delete(duplicate)
        }

        try cascadeDeletions(decks: decks, cards: cards, in: context)
        try removeDuplicateAudio(in: context)
        try rebuildReviewStates(cards: cards, rebuilds: rebuilds, in: context)

        // A deck deleted elsewhere leaves the active deck pointing at it. One
        // that is merely absent may just not have arrived yet, and replacing
        // it would then overwrite the user's choice on every device.
        if let settings,
           settings.activeDeckID == nil || decks.contains(where: { $0.id == settings.activeDeckID && $0.deletedAt != nil }),
           let replacement = LexiDataService.decksByRecentActivity(decks, activeDeckID: nil).first {
            LexiDataService.activate(replacement, in: settings)
        }

        guard context.hasChanges else { return false }
        try context.save()
        return true
    }

    /// Nothing live may belong to something deleted. A card added on one
    /// device to a deck another device deleted is kept, as a tombstone, so it
    /// can still be recovered (§28). A parent that has not arrived yet is
    /// not a deleted one: only tombstones that are present count.
    @MainActor
    private static func cascadeDeletions(decks: [Deck], cards: [Card], in context: ModelContext) throws {
        var deletedAtByDeck: [UUID: Date] = [:]
        for deck in decks {
            if let deletedAt = deck.deletedAt { deletedAtByDeck[deck.id] = deletedAt }
        }

        var deletedAtByCard: [UUID: Date] = [:]
        for card in cards {
            if card.deletedAt == nil, let deletedAt = deletedAtByDeck[card.deckID] {
                LexiDataService.softDelete(card, deletedAt: deletedAt)
            }
            if let deletedAt = card.deletedAt { deletedAtByCard[card.id] = deletedAt }
        }

        func deletedAt(deckID: UUID, cardID: UUID) -> Date? {
            deletedAtByCard[cardID] ?? deletedAtByDeck[deckID]
        }

        for state in try context.fetch(FetchDescriptor<ReviewState>(predicate: #Predicate { $0.deletedAt == nil })) {
            if let date = deletedAt(deckID: state.deckID, cardID: state.cardID) {
                LexiDataService.softDelete(state, deletedAt: date)
            }
        }

        for asset in try context.fetch(liveAssets()) {
            if let date = deletedAt(deckID: asset.deckID, cardID: asset.cardID) {
                CardMediaService.tombstone(asset, at: date)
            }
        }
    }

    /// Two devices can each record a clip for the same card. Readers already
    /// pick the newest (`CardMediaService.activeAudio`), so the older ones
    /// only waste storage: tombstone them and free their bytes. A clip whose
    /// bytes have not downloaded yet is not compared, so it can never lose to
    /// one that merely arrived first.
    @MainActor
    private static func removeDuplicateAudio(in context: ModelContext) throws {
        let audio = CardAssetKind.audio.rawValue
        let clips = try context.fetch(liveAssets()).filter { $0.kindRawValue == audio }
        for (_, group) in Dictionary(grouping: clips, by: \.cardID) where group.count > 1 {
            let downloaded = group.filter { $0.data != nil }
            guard let newest = downloaded.max(by: CardMediaService.isOlder) else { continue }
            for clip in downloaded where clip !== newest {
                CardMediaService.tombstone(clip)
            }
        }
    }

    /// Replays the events of each live card whose events hold reviews its
    /// state lacks (the same card reviewed on two devices, or a state that has
    /// not arrived yet), on a context of its own, off the main thread.
    ///
    /// A state that has recorded *more* reviews than there are events is left
    /// alone: it knows something the history does not.
    @concurrent
    nonisolated static func plannedRebuilds(in container: ModelContainer, dayStartHour: Int) async throws -> [Rebuild] {
        let context = ModelContext(container)
        var cardDescriptor = FetchDescriptor<Card>(predicate: #Predicate { $0.deletedAt == nil })
        cardDescriptor.propertiesToFetch = [\.id, \.deckID]
        let statesByCard = Dictionary(
            grouping: try context.fetch(FetchDescriptor<ReviewState>(predicate: #Predicate { $0.deletedAt == nil })),
            by: \.cardID
        )
        // Not the state blobs: this reads every event the user ever made.
        var eventDescriptor = FetchDescriptor<ReviewEvent>()
        eventDescriptor.propertiesToFetch = [\.id, \.cardID, \.reviewedAt, \.createdAt, \.ratingRawValue]
        let eventsByCard = Dictionary(grouping: try context.fetch(eventDescriptor), by: \.cardID)

        let scheduler = FSRSSchedulerService(dayStartHour: dayStartHour)
        return try context.fetch(cardDescriptor).compactMap { card in
            let state = statesByCard[card.id]?.min(by: ReviewState.isCanonical)
            let events = eventsByCard[card.id] ?? []
            guard events.count > (state?.reps ?? 0),
                  // A history that cannot be replayed leaves the state as it was.
                  let snapshot = try? ReviewReplayService.projection(
                      of: events, deckID: card.deckID, cardID: card.id, using: scheduler
                  ) else { return nil }
            return Rebuild(cardID: card.id, deckID: card.deckID, readState: state.map(ReadState.init), snapshot: snapshot)
        }
    }

    /// Leaves each live card one `ReviewState`, and applies the rebuilds to
    /// states that have not changed since they were read.
    @MainActor
    private static func rebuildReviewStates(cards: [Card], rebuilds: [Rebuild], in context: ModelContext) throws {
        let statesByCard = Dictionary(
            grouping: try context.fetch(FetchDescriptor<ReviewState>(predicate: #Predicate { $0.deletedAt == nil })),
            by: \.cardID
        )
        var liveCards: Set<UUID> = []
        var canonical: [UUID: ReviewState] = [:]
        for card in cards where card.deletedAt == nil {
            liveCards.insert(card.id)
            let states = statesByCard[card.id] ?? []
            canonical[card.id] = states.min(by: ReviewState.isCanonical)
            for duplicate in states where duplicate !== canonical[card.id] {
                context.delete(duplicate)
            }
        }

        for rebuild in rebuilds where liveCards.contains(rebuild.cardID) {
            let state = canonical[rebuild.cardID]
            // A rating made while the events were read; the next pass sees it.
            guard state.map(ReadState.init) == rebuild.readState else { continue }

            // Stamped with the last review, not "now", so two devices that
            // rebuild the same card write the very same values.
            let reviewedAt = rebuild.snapshot.lastReviewedAt ?? Date()
            if let state {
                state.apply(rebuild.snapshot, updatedAt: reviewedAt)
            } else {
                let rebuilt = ReviewState(deckID: rebuild.deckID, cardID: rebuild.cardID)
                rebuilt.apply(rebuild.snapshot, updatedAt: reviewedAt)
                context.insert(rebuilt)
            }
        }
    }

    /// Live assets, without their bytes (which can be large).
    private static func liveAssets() -> FetchDescriptor<CardAsset> {
        var descriptor = FetchDescriptor<CardAsset>(predicate: #Predicate { $0.deletedAt == nil })
        descriptor.propertiesToFetch = [\.id, \.deckID, \.cardID, \.kindRawValue, \.createdAt]
        return descriptor
    }
}
