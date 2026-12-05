//
//  CardMediaService.swift
//  Lexi
//
//  Created by Skyler Spaeth on 9/21/26.
//

import Foundation
import SwiftData

/// Turns a staged `CardMediaDraft` into `CardAsset` rows. Kept separate from
/// `LexiDataService` so the media-specific rules (one live audio clip per
/// card, tombstone-and-free-bytes on replace/remove) live in one place, but
/// it never calls `context.save()` itself — `createCard`/`updateCard` fold
/// it into their own single save, so a card and its audio commit atomically.
enum CardMediaService {
    /// The card's current voice clip, if it has a live one with its bytes
    /// present locally. If two devices each recorded one for the same card
    /// while offline, this is deterministic — newest `createdAt` wins, `id`
    /// as a tiebreak — rather than depending on fetch order (§21, §27).
    static func activeAudio(for cardID: UUID, in context: ModelContext) throws -> CardAsset? {
        let audioKind = CardAssetKind.audio.rawValue
        let descriptor = FetchDescriptor<CardAsset>(
            predicate: #Predicate<CardAsset> {
                $0.cardID == cardID && $0.deletedAt == nil && $0.kindRawValue == audioKind && $0.data != nil
            }
        )
        return activeAudio(among: try context.fetch(descriptor))
    }

    /// Same newest-wins selection as `activeAudio(for:in:)`, but over an
    /// already-fetched array — for SwiftUI views holding a `@Query` of a
    /// card's assets that want to stay reactive without fetching themselves.
    static func activeAudio(among assets: [CardAsset]) -> CardAsset? {
        assets
            .filter { $0.kind == .audio && $0.deletedAt == nil && $0.data != nil }
            .max(by: { isOlder($0, $1) })
    }

    /// The order clips are ranked in: newest `createdAt` wins, `id` as a tiebreak.
    nonisolated static func isOlder(_ lhs: CardAsset, _ rhs: CardAsset) -> Bool {
        lhs.createdAt == rhs.createdAt
            ? lhs.id.uuidString < rhs.id.uuidString
            : lhs.createdAt < rhs.createdAt
    }

    /// Whether `draft` would actually change anything, so callers like
    /// `updateCard` can fold it into their own "did anything change" guard.
    static func hasChanges(_ draft: CardMediaDraft) -> Bool {
        if case .unchanged = draft.audio { return false }
        return true
    }

    /// Applies a staged media change for a card. Does not save — the caller
    /// saves once, alongside its own card/text changes.
    static func apply(_ draft: CardMediaDraft, cardID: UUID, deckID: UUID, in context: ModelContext) throws {
        switch draft.audio {
        case .unchanged:
            return

        case .removed:
            if let existing = try activeAudio(for: cardID, in: context) {
                tombstone(existing)
            }

        case .replaced(let clip):
            if let existing = try activeAudio(for: cardID, in: context) {
                tombstone(existing)
            }
            let data = try Data(contentsOf: clip.fileURL)
            // The bytes now live in the asset — the staged temp file is
            // spent. Not deleting it here would just wait for the
            // next-launch sweep, but there's no reason to hold onto it.
            try? FileManager.default.removeItem(at: clip.fileURL)
            let asset = CardAsset(
                deckID: deckID,
                cardID: cardID,
                kind: .audio,
                data: data,
                originalFileName: clip.originalFileName,
                mimeType: StagedAudioClip.mimeType,
                durationSeconds: clip.duration,
                isGenerated: clip.isGenerated
            )
            context.insert(asset)
        }
    }

    /// Tombstones a single asset and frees its bytes immediately, rather
    /// than waiting for the future purge (§28) — a tombstone only needs
    /// `id` + `deletedAt` to sync the delete, and audio can be sizeable.
    /// Callers soft-deleting several related rows together (a card and its
    /// review states, say) should pass the same `date` to all of them, as
    /// `LexiDataService` already does elsewhere.
    static func tombstone(_ asset: CardAsset, at date: Date = Date()) {
        asset.deletedAt = date
        asset.updatedAt = date
        asset.data = nil
    }

    /// All live assets belonging to a card, regardless of kind — used by
    /// card deletion, which tombstones every asset a card has.
    static func liveAssets(forCardID cardID: UUID, in context: ModelContext) throws -> [CardAsset] {
        try context.fetch(
            FetchDescriptor<CardAsset>(
                predicate: #Predicate<CardAsset> { $0.cardID == cardID && $0.deletedAt == nil }
            )
        )
    }

    /// All live assets belonging to a deck — used by deck deletion.
    static func liveAssets(forDeckID deckID: UUID, in context: ModelContext) throws -> [CardAsset] {
        try context.fetch(
            FetchDescriptor<CardAsset>(
                predicate: #Predicate<CardAsset> { $0.deckID == deckID && $0.deletedAt == nil }
            )
        )
    }
}
