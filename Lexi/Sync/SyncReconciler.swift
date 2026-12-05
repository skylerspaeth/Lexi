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
//  Only what other devices send can need repair, so a pass looks at the
//  store's history first and does nothing unless something not saved by Lexi
//  itself has arrived since the last complete pass. When something has, the
//  whole store is read off the main thread, and the main context then makes
//  only the repairs that were found. A background context's save would
//  silently overwrite a rating made meanwhile (it does not fail), which is why
//  the repairs are made on the main context, and a rebuilt state is applied
//  only if the state is still as it was read, otherwise left to the next pass.
//

import Foundation
import SwiftData

enum SyncReconciler {
    /// The author of every save Lexi makes itself (`LexiModelContainer.make`,
    /// the deck import), which tells them apart from sync's in the history.
    nonisolated static let localAuthor = "Lexi"
    private nonisolated static let tokenKey = "SyncReconciler.lastImportToken"

    /// The repairs a pass found, by ID.
    nonisolated struct Plan: Sendable {
        /// The newest change from elsewhere the plan covers, kept once all of it is applied.
        let token: Data
        var deletedCards: [UUID: Date] = [:]
        var deletedStates: [UUID: Date] = [:]
        var deletedAssets: [UUID: Date] = [:]
        var duplicateStates: Set<UUID> = []
        var rebuilds: [Rebuild] = []
    }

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
    static func reconcile(in context: ModelContext, defaults: UserDefaults = .standard) async throws -> Bool {
        let dayStartHour = LexiDataService.canonicalSettings(try context.fetch(FetchDescriptor<AppSettings>()))?.dayStartHour
        guard let plan = try await plan(
            in: context.container, after: defaults.data(forKey: tokenKey),
            dayStartHour: dayStartHour ?? FSRSSchedulerService.defaultDayStartHour
        ) else { return false }
        let result = try apply(plan, in: context)
        if result.isComplete { defaults.set(plan.token, forKey: tokenKey) }
        return result.changed
    }

    // MARK: - Planning, off the main thread

    /// What needs repair, or nil if nothing has arrived from elsewhere since
    /// `lastToken`, read on a context of its own.
    @concurrent
    nonisolated static func plan(in container: ModelContainer, after lastToken: Data?, dayStartHour: Int) async throws -> Plan? {
        let context = ModelContext(container)
        guard let token = try newestImport(in: context, after: lastToken) else { return nil }
        var plan = Plan(token: token)

        // Nothing live may belong to something deleted. A card added on one
        // device to a deck another device deleted is kept, as a tombstone, so
        // it can still be recovered (§28). A parent that has not arrived yet
        // is not a deleted one: only tombstones that are present count.
        var deletedAtByDeck: [UUID: Date] = [:]
        for deck in try context.fetch(FetchDescriptor<Deck>(predicate: #Predicate { $0.deletedAt != nil })) {
            deletedAtByDeck[deck.id] = deck.deletedAt
        }
        var cardDescriptor = FetchDescriptor<Card>()
        cardDescriptor.propertiesToFetch = [\.id, \.deckID, \.deletedAt]
        var deletedAtByCard: [UUID: Date] = [:]
        var liveCards: [Card] = []
        for card in try context.fetch(cardDescriptor) {
            if let deletedAt = card.deletedAt ?? deletedAtByDeck[card.deckID] {
                if card.deletedAt == nil { plan.deletedCards[card.id] = deletedAt }
                deletedAtByCard[card.id] = deletedAt
            } else {
                liveCards.append(card)
            }
        }
        func deletedAt(deckID: UUID, cardID: UUID) -> Date? {
            deletedAtByCard[cardID] ?? deletedAtByDeck[deckID]
        }

        var liveStates: [ReviewState] = []
        for state in try context.fetch(FetchDescriptor<ReviewState>(predicate: #Predicate { $0.deletedAt == nil })) {
            if let date = deletedAt(deckID: state.deckID, cardID: state.cardID) {
                plan.deletedStates[state.id] = date
            } else {
                liveStates.append(state)
            }
        }

        // Live assets, without their bytes (which can be large).
        var assetDescriptor = FetchDescriptor<CardAsset>(predicate: #Predicate { $0.deletedAt == nil })
        assetDescriptor.propertiesToFetch = [\.id, \.deckID, \.cardID, \.kindRawValue, \.createdAt]
        let audio = CardAssetKind.audio.rawValue
        var clips: [CardAsset] = []
        for asset in try context.fetch(assetDescriptor) {
            if let date = deletedAt(deckID: asset.deckID, cardID: asset.cardID) {
                plan.deletedAssets[asset.id] = date
            } else if asset.kindRawValue == audio {
                clips.append(asset)
            }
        }

        // Two devices can each record a clip for the same card. Readers
        // already pick the newest (`CardMediaService.activeAudio`), so the
        // older ones only waste storage: tombstone them and free their bytes.
        // A clip whose bytes have not downloaded yet is not compared, so it
        // can never lose to one that merely arrived first.
        let now = Date()
        for (_, group) in Dictionary(grouping: clips, by: \.cardID) where group.count > 1 {
            let downloaded = group.filter { $0.data != nil }
            guard let newest = downloaded.max(by: CardMediaService.isOlder) else { continue }
            for clip in downloaded where clip !== newest {
                plan.deletedAssets[clip.id] = now
            }
        }

        // Each live card keeps one `ReviewState`, which must agree with its
        // events. The state is only a projection, so it is rebuilt by replaying
        // the card's events when they hold reviews it lacks (the same card
        // reviewed on two devices, or a state that has not arrived yet). A
        // state that has recorded *more* reviews than there are events is left
        // alone: it knows something the history does not.
        let statesByCard = Dictionary(grouping: liveStates, by: \.cardID)
        // Not the state blobs: this reads every event the user ever made.
        var eventDescriptor = FetchDescriptor<ReviewEvent>()
        eventDescriptor.propertiesToFetch = [\.id, \.cardID, \.reviewedAt, \.createdAt, \.ratingRawValue]
        let eventsByCard = Dictionary(grouping: try context.fetch(eventDescriptor), by: \.cardID)
        let scheduler = FSRSSchedulerService(dayStartHour: dayStartHour)

        for card in liveCards {
            let states = statesByCard[card.id] ?? []
            let state = states.min(by: ReviewState.isCanonical)
            for duplicate in states where duplicate !== state {
                plan.duplicateStates.insert(duplicate.id)
            }

            let events = eventsByCard[card.id] ?? []
            guard events.count > (state?.reps ?? 0),
                  // A history that cannot be replayed leaves the state as it was.
                  let snapshot = try? ReviewReplayService.projection(
                      of: events, deckID: card.deckID, cardID: card.id, using: scheduler
                  ) else { continue }
            plan.rebuilds.append(
                Rebuild(cardID: card.id, deckID: card.deckID, readState: state.map(ReadState.init), snapshot: snapshot)
            )
        }
        return plan
    }

    /// The newest change in the history that Lexi did not save itself (an
    /// import from iCloud) after `lastToken`, encoded, or nil if there is none.
    /// A change with no author counts as one from elsewhere, so a missing
    /// author can only cause an extra pass, never a missed one.
    private nonisolated static func newestImport(in context: ModelContext, after lastToken: Data?) throws -> Data? {
        let author = localAuthor
        let last = lastToken.flatMap { try? JSONDecoder().decode(DefaultHistoryToken.self, from: $0) }
        var descriptor = HistoryDescriptor<DefaultHistoryTransaction>(
            predicate: last.map { last in #Predicate { $0.token > last && ($0.author == nil || $0.author != author) } }
                ?? #Predicate { $0.author == nil || $0.author != author },
            sortBy: [SortDescriptor(\.transactionIdentifier, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        do {
            return try context.fetchHistory(descriptor).first.map { try JSONEncoder().encode($0.token) }
        } catch let error as SwiftDataError where error == .historyTokenExpired && last != nil {
            return try newestImport(in: context, after: nil)
        }
    }

    // MARK: - Applying, on the main context

    /// Makes the repairs in `plan` that still apply, and saves if anything
    /// changed. It is complete unless a rebuild was skipped because its card's
    /// state changed after it was read.
    @MainActor
    static func apply(_ plan: Plan, in context: ModelContext) throws -> (changed: Bool, isComplete: Bool) {
        let decks = try context.fetch(FetchDescriptor<Deck>())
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

        for card in try inBatches(Array(plan.deletedCards.keys), { ids in
            try context.fetch(FetchDescriptor<Card>(predicate: #Predicate { $0.deletedAt == nil && ids.contains($0.id) }))
        }) {
            LexiDataService.softDelete(card, deletedAt: plan.deletedCards[card.id]!)
        }
        for state in try inBatches(Array(plan.deletedStates.keys), { ids in
            try context.fetch(FetchDescriptor<ReviewState>(predicate: #Predicate { $0.deletedAt == nil && ids.contains($0.id) }))
        }) {
            LexiDataService.softDelete(state, deletedAt: plan.deletedStates[state.id]!)
        }
        for asset in try inBatches(Array(plan.deletedAssets.keys), { ids in
            try context.fetch(FetchDescriptor<CardAsset>(predicate: #Predicate { $0.deletedAt == nil && ids.contains($0.id) }))
        }) {
            CardMediaService.tombstone(asset, at: plan.deletedAssets[asset.id]!)
        }
        for state in try inBatches(Array(plan.duplicateStates), { ids in
            try context.fetch(FetchDescriptor<ReviewState>(predicate: #Predicate { ids.contains($0.id) }))
        }) {
            context.delete(state)
        }

        var isComplete = true
        let rebuildIDs = plan.rebuilds.map(\.cardID)
        let liveCardIDs = Set(try inBatches(rebuildIDs) { ids in
            try context.fetch(FetchDescriptor<Card>(predicate: #Predicate { $0.deletedAt == nil && ids.contains($0.id) }))
        }.map(\.id))
        let statesByCard = Dictionary(
            grouping: try inBatches(rebuildIDs) { ids in
                try context.fetch(FetchDescriptor<ReviewState>(predicate: #Predicate { $0.deletedAt == nil && ids.contains($0.cardID) }))
            }.filter { !plan.duplicateStates.contains($0.id) },
            by: \.cardID
        )
        for rebuild in plan.rebuilds where liveCardIDs.contains(rebuild.cardID) {
            let state = statesByCard[rebuild.cardID]?.min(by: ReviewState.isCanonical)
            // A rating made while the events were read; the next pass sees it.
            guard state.map(ReadState.init) == rebuild.readState else {
                isComplete = false
                continue
            }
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

        // A deck deleted elsewhere leaves the active deck pointing at it. One
        // that is merely absent may just not have arrived yet, and replacing
        // it would then overwrite the user's choice on every device.
        if let settings,
           settings.activeDeckID == nil || decks.contains(where: { $0.id == settings.activeDeckID && $0.deletedAt != nil }),
           let replacement = LexiDataService.decksByRecentActivity(decks, activeDeckID: nil).first {
            LexiDataService.activate(replacement, in: settings)
        }

        guard context.hasChanges else { return (false, isComplete) }
        try context.save()
        return (true, isComplete)
    }

    /// Fetches by a list of IDs a slice at a time, since SQLite limits how
    /// many values one query can hold and a first sync can need thousands.
    @MainActor
    private static func inBatches<T>(_ ids: [UUID], _ fetch: ([UUID]) throws -> [T]) rethrows -> [T] {
        try stride(from: 0, to: ids.count, by: 500).flatMap { try fetch(Array(ids[$0 ..< min($0 + 500, ids.count)])) }
    }
}
