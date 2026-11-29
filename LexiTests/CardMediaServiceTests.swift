//
//  CardMediaServiceTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 9/21/26.
//

import Testing
import Foundation
import SwiftData
@testable import Lexi_Languages

@MainActor
struct CardMediaServiceTests {

    @Test func creatingCardWithAudioAttachesOneAssetInOneSave() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let clip = try makeStagedClip(bytes: 4_096)

        let card = try LexiDataService.createCard(
            front: "hola",
            back: "hello",
            media: CardMediaDraft(audio: .replaced(clip)),
            deck: deck,
            in: context
        )

        let asset = try #require(try CardMediaService.activeAudio(for: card.id, in: context))
        #expect(asset.kind == .audio)
        #expect(asset.deckID == deck.id)
        #expect(asset.cardID == card.id)
        #expect(asset.data?.count == 4_096)
        #expect(asset.deletedAt == nil)
    }

    @Test func generatedClipsAreMarkedAndRecordedOnesAreNot() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Russian", emoji: "🇷🇺", in: context)

        var generatedClip = try makeStagedClip(bytes: 512)
        generatedClip.isGenerated = true
        let generatedCard = try LexiDataService.createCard(
            front: "привет",
            back: "hello",
            media: CardMediaDraft(audio: .replaced(generatedClip)),
            deck: deck,
            in: context
        )
        let recordedCard = try LexiDataService.createCard(
            front: "пока",
            back: "bye",
            media: CardMediaDraft(audio: .replaced(try makeStagedClip(bytes: 512))),
            deck: deck,
            in: context
        )

        #expect(try CardMediaService.activeAudio(for: generatedCard.id, in: context)?.isGenerated == true)
        #expect(try CardMediaService.activeAudio(for: recordedCard.id, in: context)?.isGenerated == false)
    }

    @Test func replacingAudioTombstonesThePreviousAssetAndFreesItsBytes() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let firstClip = try makeStagedClip(bytes: 1_000)
        let card = try LexiDataService.createCard(
            front: "hola",
            back: "hello",
            media: CardMediaDraft(audio: .replaced(firstClip)),
            deck: deck,
            in: context
        )
        let firstAsset = try #require(try CardMediaService.activeAudio(for: card.id, in: context))

        let secondClip = try makeStagedClip(bytes: 2_000)
        try LexiDataService.updateCard(
            card,
            front: card.frontText,
            back: card.backText,
            note: card.note,
            media: CardMediaDraft(audio: .replaced(secondClip)),
            in: context
        )

        let allAssets = try context.fetch(FetchDescriptor<CardAsset>())
        #expect(allAssets.count == 2)
        #expect(firstAsset.deletedAt != nil)
        #expect(firstAsset.data == nil)

        let active = try #require(try CardMediaService.activeAudio(for: card.id, in: context))
        #expect(active.id != firstAsset.id)
        #expect(active.data?.count == 2_000)
    }

    @Test func removingAudioTombstonesTheActiveAsset() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let clip = try makeStagedClip(bytes: 512)
        let card = try LexiDataService.createCard(
            front: "hola",
            back: "hello",
            media: CardMediaDraft(audio: .replaced(clip)),
            deck: deck,
            in: context
        )

        try LexiDataService.updateCard(
            card,
            front: card.frontText,
            back: card.backText,
            note: card.note,
            media: CardMediaDraft(audio: .removed),
            in: context
        )

        #expect(try CardMediaService.activeAudio(for: card.id, in: context) == nil)
    }

    @Test func audioOnlyEditIsNotSilentlyDropped() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let card = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
        let previousUpdatedAt = card.updatedAt
        let clip = try makeStagedClip(bytes: 256)

        try LexiDataService.updateCard(
            card,
            front: card.frontText,
            back: card.backText,
            note: card.note,
            media: CardMediaDraft(audio: .replaced(clip)),
            in: context
        )

        #expect(try CardMediaService.activeAudio(for: card.id, in: context) != nil)
        #expect(card.updatedAt >= previousUpdatedAt)
    }

    @Test func deletingCardTombstonesItsAudioButKeepsTheCardTombstoneable() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let clip = try makeStagedClip(bytes: 128)
        let card = try LexiDataService.createCard(
            front: "hola",
            back: "hello",
            media: CardMediaDraft(audio: .replaced(clip)),
            deck: deck,
            in: context
        )
        let asset = try #require(try CardMediaService.activeAudio(for: card.id, in: context))

        try LexiDataService.deleteCard(card, in: context)

        #expect(card.deletedAt != nil)
        #expect(asset.deletedAt != nil)
        #expect(asset.data == nil)
    }

    @Test func deletingSeveralCardsTombstonesThemAndLeavesTheRest() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let cards = try ["uno", "dos", "tres"].map { front in
            try LexiDataService.createCard(
                front: front,
                back: nil,
                media: CardMediaDraft(audio: .replaced(try makeStagedClip(bytes: 128))),
                deck: deck,
                in: context
            )
        }

        try LexiDataService.deleteCards([cards[0], cards[2]], in: context)

        #expect(cards.map { $0.deletedAt != nil } == [true, false, true])
        let states = try context.fetch(FetchDescriptor<ReviewState>())
        #expect(Set(states.filter { $0.deletedAt != nil }.map(\.cardID)) == [cards[0].id, cards[2].id])
        let clips = try context.fetch(FetchDescriptor<CardAsset>())
        #expect(Set(clips.filter { $0.deletedAt == nil }.map(\.cardID)) == [cards[1].id])
        #expect(!context.hasChanges)

        // Deleting again changes nothing.
        let firstDeletion = cards[0].deletedAt
        try LexiDataService.deleteCards([cards[0]], in: context)
        #expect(cards[0].deletedAt == firstDeletion)
    }

    @Test func deletingDeckTombstonesAllOfItsCardsAudio() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let clip = try makeStagedClip(bytes: 128)
        let card = try LexiDataService.createCard(
            front: "hola",
            back: "hello",
            media: CardMediaDraft(audio: .replaced(clip)),
            deck: deck,
            in: context
        )
        let asset = try #require(try CardMediaService.activeAudio(for: card.id, in: context))

        try LexiDataService.deleteDeck(deck, in: context)

        #expect(asset.deletedAt != nil)
        #expect(asset.data == nil)
    }

    @Test func twoOfflineDevicesRecordingForTheSameCardResolveDeterministically() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let card = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
        let base = Date()

        // Simulate two devices independently inserting a live audio asset
        // for the same card while offline, as sync would merge them,
        // without going through `CardMediaService.apply` (which would
        // tombstone the earlier one) — the merge itself never does that.
        let older = CardAsset(
            deckID: deck.id, cardID: card.id, kind: .audio,
            data: Data(repeating: 1, count: 10), createdAt: base
        )
        let newer = CardAsset(
            deckID: deck.id, cardID: card.id, kind: .audio,
            data: Data(repeating: 2, count: 10), createdAt: base.addingTimeInterval(60)
        )
        context.insert(older)
        context.insert(newer)
        try context.save()

        let active = try #require(try CardMediaService.activeAudio(for: card.id, in: context))
        #expect(active.id == newer.id)
    }

    // MARK: - Helpers

    private func makeContext() throws -> ModelContext {
        ModelContext(try LexiModelContainer.make(isStoredInMemoryOnly: true))
    }

    private func makeStagedClip(bytes: Int) throws -> StagedAudioClip {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        try Data(repeating: 0xAB, count: bytes).write(to: url)
        return StagedAudioClip(fileURL: url, duration: 1.5, originalFileName: "clip.m4a")
    }
}
