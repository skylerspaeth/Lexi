//
//  DeckArchiveTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 9/22/26.
//

import Testing
import Foundation
import SwiftData
@testable import Lexi_Languages

@MainActor
struct DeckArchiveTests {

    @Test func exportingAndImportingRoundTripsACardsAudio() async throws {
        let sourceContext = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: sourceContext)
        let clip = try makeStagedClip(bytes: 2_048)
        let card = try LexiDataService.createCard(
            front: "hola",
            back: "hello",
            media: CardMediaDraft(audio: .replaced(clip)),
            deck: deck,
            in: sourceContext
        )
        let originalAsset = try #require(try CardMediaService.activeAudio(for: card.id, in: sourceContext))
        let originalData = try #require(originalAsset.data)
        let originalDuration = try #require(originalAsset.durationSeconds)

        let bundle = try DeckExportService.buildDocument(
            for: deck,
            includeProgress: false,
            includeAudio: true,
            in: sourceContext
        )
        #expect(bundle.document.decks[0].cards[0].assets.count == 1)
        let zipData = try await DeckArchive.makeZipData(for: bundle)

        // Import into a completely separate store, the way a real transfer
        // between two Lexi installs would.
        let destinationContext = try makeContext()
        let decoded = try DeckImportService.decode(zipData)
        try DeckImportService.validate(decoded)
        let importedDeck = try DeckImportService.importDeck(
            from: decoded.decks[0],
            name: decoded.decks[0].name,
            emoji: decoded.decks[0].emoji,
            includeProgress: false,
            includeAudio: true,
            archiveData: zipData,
            in: destinationContext
        )

        let importedCards = try destinationContext.fetch(FetchDescriptor<Card>())
        let importedCard = try #require(importedCards.first { $0.deckID == importedDeck.id })
        let importedAsset = try #require(try CardMediaService.activeAudio(for: importedCard.id, in: destinationContext))

        #expect(importedAsset.id != card.id)
        #expect(importedAsset.cardID == importedCard.id)
        #expect(importedAsset.data == originalData)
        // Regression: an earlier version of the importer never carried
        // durationSeconds through, so an imported clip looked like it had
        // no audio at all on the Card Info page even though it played fine
        // (playback only ever needed the bytes, not this field).
        #expect(importedAsset.durationSeconds == originalDuration)
    }

    @Test func excludingAudioAtExportOmitsAssetsEntirely() async throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let clip = try makeStagedClip(bytes: 512)
        try LexiDataService.createCard(
            front: "hola",
            back: "hello",
            media: CardMediaDraft(audio: .replaced(clip)),
            deck: deck,
            in: context
        )

        let bundle = try DeckExportService.buildDocument(
            for: deck,
            includeProgress: false,
            includeAudio: false,
            in: context
        )

        #expect(bundle.document.decks[0].cards[0].assets.isEmpty)
        #expect(bundle.assetFiles.isEmpty)
    }

    @Test func importingSkipsAnAssetWithAnUnsafePath() async throws {
        let zipData = try await archiveWithNoAssetFiles()
        let exportedCard = ExportedCard(
            id: UUID(),
            frontText: "hola",
            backText: "hello",
            slotValues: [],
            note: "",
            createdAt: Date(),
            updatedAt: Date(),
            assets: [
                ExportedCardAsset(id: UUID(), kind: .audio, fileName: "../../etc/passwd", mimeType: nil)
            ]
        )
        let exportedDeck = ExportedDeck(
            id: UUID(), name: "Spanish", emoji: "🇪🇸", labelSlots: .languageLearningDefaults,
            createdAt: Date(), updatedAt: Date(), cards: [exportedCard]
        )

        let context = try makeContext()
        let deck = try DeckImportService.importDeck(
            from: exportedDeck,
            name: "Spanish",
            emoji: "🇪🇸",
            includeProgress: false,
            includeAudio: true,
            archiveData: zipData,
            in: context
        )

        let cards = try context.fetch(FetchDescriptor<Card>())
        let card = try #require(cards.first { $0.deckID == deck.id })
        #expect(try CardMediaService.activeAudio(for: card.id, in: context) == nil)
    }

    @Test func importingSkipsAMissingAssetEntry() async throws {
        let zipData = try await archiveWithNoAssetFiles()
        let exportedCard = ExportedCard(
            id: UUID(),
            frontText: "hola",
            backText: "hello",
            slotValues: [],
            note: "",
            createdAt: Date(),
            updatedAt: Date(),
            assets: [
                ExportedCardAsset(id: UUID(), kind: .audio, fileName: "assets/does-not-exist.m4a", mimeType: nil)
            ]
        )
        let exportedDeck = ExportedDeck(
            id: UUID(), name: "Spanish", emoji: "🇪🇸", labelSlots: .languageLearningDefaults,
            createdAt: Date(), updatedAt: Date(), cards: [exportedCard]
        )

        let context = try makeContext()
        let deck = try DeckImportService.importDeck(
            from: exportedDeck,
            name: "Spanish",
            emoji: "🇪🇸",
            includeProgress: false,
            includeAudio: true,
            archiveData: zipData,
            in: context
        )

        let cards = try context.fetch(FetchDescriptor<Card>())
        let card = try #require(cards.first { $0.deckID == deck.id })
        #expect(card.frontText == "hola")
        #expect(try CardMediaService.activeAudio(for: card.id, in: context) == nil)
    }

    @Test func readAssetDataRejectsAnEntryOverTheSizeCap() async throws {
        let oversized = Data(count: 9 * 1_024 * 1_024)
        let bundle = DeckExportBundle(
            document: LexiDeckExportDocument(includesProgress: false, decks: []),
            assetFiles: ["assets/big.m4a": oversized]
        )
        let zipData = try await DeckArchive.makeZipData(for: bundle)

        #expect(DeckArchive.readAssetData(named: "assets/big.m4a", from: zipData) == nil)
    }

    // MARK: - Helpers

    private func makeContext() throws -> ModelContext {
        ModelContext(try LexiModelContainer.make(isStoredInMemoryOnly: true))
    }

    private func makeStagedClip(bytes: Int) throws -> StagedAudioClip {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        try Data(repeating: 0xCD, count: bytes).write(to: url)
        return StagedAudioClip(fileURL: url, duration: 1.0, originalFileName: "clip.m4a")
    }

    /// A minimal, validly-formed archive with no asset entries — enough for
    /// `DeckArchive.readAssetData` to open successfully and correctly find
    /// nothing at whatever path a test's manifest claims.
    private func archiveWithNoAssetFiles() async throws -> Data {
        let bundle = DeckExportBundle(
            document: LexiDeckExportDocument(includesProgress: false, decks: []),
            assetFiles: [:]
        )
        return try await DeckArchive.makeZipData(for: bundle)
    }
}
