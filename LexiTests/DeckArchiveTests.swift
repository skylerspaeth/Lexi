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

    @Test func generatedAudioStaysMarkedAsGeneratedThroughExportAndImport() async throws {
        let sourceContext = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Russian", emoji: "🇷🇺", in: sourceContext)
        var generated = try makeStagedClip(bytes: 256)
        generated.isGenerated = true
        let generatedCard = try LexiDataService.createCard(
            front: "привет",
            back: "hello",
            media: CardMediaDraft(audio: .replaced(generated)),
            deck: deck,
            in: sourceContext
        )
        let recordedCard = try LexiDataService.createCard(
            front: "пока",
            back: "bye",
            media: CardMediaDraft(audio: .replaced(try makeStagedClip(bytes: 256))),
            deck: deck,
            in: sourceContext
        )

        let bundle = try DeckExportService.buildDocument(
            for: deck,
            includeProgress: false,
            includeAudio: true,
            in: sourceContext
        )
        let exportedFlags = Dictionary(
            uniqueKeysWithValues: bundle.document.decks[0].cards.map { ($0.frontText, $0.assets.first?.isGenerated) }
        )
        #expect(exportedFlags["привет"] == true)
        #expect(exportedFlags["пока"] == false)
        #expect(bundle.document.specVersion == lexiExportSpecVersion)

        let zipData = try await DeckArchive.makeZipData(for: bundle)
        let destinationContext = try makeContext()
        let decoded = try DeckImportService.decode(zipData)
        try DeckImportService.validate(decoded)
        let importedDeck = try DeckImportService.importDeck(
            from: decoded.decks[0],
            name: "Russian",
            emoji: "🇷🇺",
            includeProgress: false,
            includeAudio: true,
            archiveData: zipData,
            in: destinationContext
        )

        let importedCards = try destinationContext.fetch(FetchDescriptor<Card>()).filter { $0.deckID == importedDeck.id }
        let importedGenerated = try #require(importedCards.first { $0.frontText == "привет" })
        let importedRecorded = try #require(importedCards.first { $0.frontText == "пока" })
        #expect(try CardMediaService.activeAudio(for: importedGenerated.id, in: destinationContext)?.isGenerated == true)
        #expect(try CardMediaService.activeAudio(for: importedRecorded.id, in: destinationContext)?.isGenerated == false)
        _ = (generatedCard, recordedCard)
    }

    @Test func reimportingADeckWithProgressDoesNotDoubleCountItsReviews() async throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)
        let card = try LexiDataService.createCard(front: "hola", back: "hello", deck: deck, in: context)
        let state = try #require(try context.fetch(FetchDescriptor<ReviewState>()).first { $0.cardID == card.id })
        let review = try ReviewSessionService.recordReview(card: card, reviewState: state, rating: .good, duration: 90, in: context)

        let bundle = try DeckExportService.buildDocument(for: deck, includeProgress: true, includeAudio: false, in: context)
        let decoded = try DeckImportService.decode(try await DeckArchive.makeZipData(for: bundle))
        try DeckImportService.importDeck(from: decoded.decks[0], name: "Copy", emoji: "🇪🇸", includeProgress: true, in: context)

        let events = try context.fetch(FetchDescriptor<ReviewEvent>())
        #expect(events.count == 2)
        #expect(events.allSatisfy { $0.id == review.id })
        #expect(PracticeStatsService.totalReviewsAllDecks(reviewEvents: events) == 1)
        #expect(PracticeStatsService.timeSpentMinutesAllDecks(reviewEvents: events) == 2)
    }

    @Test func importingInTheBackgroundSavesEveryCardAndReportsProgress() async throws {
        let container = try LexiModelContainer.make(isStoredInMemoryOnly: true)
        let source = ModelContext(container)
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: source)
        for word in ["uno", "dos", "tres"] {
            try LexiDataService.createCard(front: word, back: nil, deck: deck, in: source)
        }
        let bundle = try DeckExportService.buildDocument(for: deck, includeProgress: false, includeAudio: false, in: source)
        let zipData = try await DeckArchive.makeZipData(for: bundle)
        let decoded = try DeckImportService.decode(zipData)

        let reports = Reports()
        let id = try await DeckImportService.importDeckInBackground(
            from: decoded.decks[0], name: "Copy", emoji: "🇪🇸", includeProgress: false, includeAudio: false,
            includeVoice: false, archiveData: zipData, newCardsPerDay: 10, into: container
        ) { reports.add($0) }

        let cards = try ModelContext(container).fetch(FetchDescriptor<Card>()).filter { $0.deckID == id }
        #expect(Set(cards.map(\.frontText)) == ["uno", "dos", "tres"])
        #expect(reports.values.first == 0)
        #expect(reports.values.last == 1)
    }

    private final class Reports: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [Double] = []
        var values: [Double] { lock.withLock { stored } }
        func add(_ value: Double) { lock.withLock { stored.append(value) } }
    }

    @Test func aDecksVoiceLanguageSurvivesExportAndImport() async throws {
        let sourceContext = try makeContext()
        let deck = try LexiDataService.createDeck(
            name: "Dutch", emoji: "🇳🇱", voiceLanguageCode: "nl", in: sourceContext
        )
        try LexiDataService.createCard(front: "hallo", back: "hello", deck: deck, in: sourceContext)

        let bundle = try DeckExportService.buildDocument(
            for: deck, includeProgress: false, includeAudio: false, in: sourceContext
        )
        #expect(bundle.document.decks[0].voiceLanguage == "nl")

        let zipData = try await DeckArchive.makeZipData(for: bundle)
        let decoded = try DeckImportService.decode(zipData)
        let imported = try DeckImportService.importDeck(
            from: decoded.decks[0], name: "Dutch", emoji: "🇳🇱", includeProgress: false,
            in: try makeContext()
        )
        #expect(imported.voiceLanguageCode == "nl")
    }

    @Test func aDecksChosenVoiceSurvivesExportAndImportOnlyIfItSpeaksTheLanguage() async throws {
        let sourceContext = try makeContext()
        let rdh = VoicePack.voices(forLanguage: "nl").first { $0.gender == .male }!.id
        let deck = try LexiDataService.createDeck(
            name: "Dutch", emoji: "🇳🇱", voiceLanguageCode: "nl", voiceID: rdh, in: sourceContext
        )
        try LexiDataService.createCard(front: "hallo", back: "hello", deck: deck, in: sourceContext)

        let bundle = try DeckExportService.buildDocument(
            for: deck, includeProgress: false, includeAudio: false, in: sourceContext
        )
        #expect(bundle.document.decks[0].voice == rdh)

        let imported = try DeckImportService.importDeck(
            from: bundle.document.decks[0], name: "Dutch", emoji: "🇳🇱", includeProgress: false,
            in: try makeContext()
        )
        #expect(imported.voiceID == rdh)
        #expect(imported.voicePack?.id == rdh)

        // A voice this build doesn't have for the language (gone, or another
        // language's) leaves the deck with none, rather than a substitute.
        for unsupported in ["vits-piper-no_NO-talesyntese-medium", "a-voice-since-removed"] {
            var changed = bundle.document.decks[0]
            changed.voice = unsupported
            let without = try DeckImportService.importDeck(
                from: changed, name: "Dutch", emoji: "🇳🇱", includeProgress: false, in: try makeContext()
            )
            #expect(without.voiceLanguageCode == nil)
            #expect(without.voiceID == nil)
        }

        let refused = try DeckImportService.importDeck(
            from: bundle.document.decks[0], name: "Dutch", emoji: "🇳🇱", includeProgress: false, includeVoice: false,
            in: try makeContext()
        )
        #expect(refused.voiceLanguageCode == nil)
        #expect(refused.voiceID == nil)
    }

    @Test func importingALanguageWithNoVoiceLeavesTheDeckWithoutOne() throws {
        var exported = ExportedDeck(
            id: UUID(), name: "Klingon", emoji: "🖖", labelSlots: [], createdAt: .now, updatedAt: .now, cards: [],
            voiceLanguage: "tlh"
        )
        let imported = try DeckImportService.importDeck(
            from: exported, name: "Klingon", emoji: "🖖", includeProgress: false, in: try makeContext()
        )
        #expect(imported.voiceLanguageCode == nil)

        exported.voiceLanguage = nil
        let withNone = try DeckImportService.importDeck(
            from: exported, name: "Klingon", emoji: "🖖", includeProgress: false, in: try makeContext()
        )
        #expect(withNone.voiceLanguageCode == nil)
    }

    @Test func importAcceptsOlderSpecVersionsButNotNewerOnes() throws {
        func document(specVersion: Int) -> LexiDeckExportDocument {
            var document = LexiDeckExportDocument(
                includesProgress: false,
                decks: [ExportedDeck(
                    id: UUID(), name: "D", emoji: "🇷🇺", labelSlots: [], createdAt: .now, updatedAt: .now, cards: []
                )]
            )
            document.specVersion = specVersion
            return document
        }

        try DeckImportService.validate(document(specVersion: 1))
        try DeckImportService.validate(document(specVersion: lexiExportSpecVersion))
        #expect(throws: DeckImportError.unsupportedSpecVersion(found: lexiExportSpecVersion + 1)) {
            try DeckImportService.validate(document(specVersion: lexiExportSpecVersion + 1))
        }
        #expect(throws: DeckImportError.unsupportedSpecVersion(found: 0)) {
            try DeckImportService.validate(document(specVersion: 0))
        }
    }

    @Test func version1AssetsWithoutTheGeneratedFlagDecodeAsNotGenerated() throws {
        let json = """
        {"specVersion":1,"id":"11111111-2222-3333-4444-555555555555","kind":"audio","fileName":"assets/x.m4a"}
        """
        let asset = try DeckExportCoding.decoder.decode(ExportedCardAsset.self, from: Data(json.utf8))
        #expect(asset.isGenerated == nil)
        #expect((asset.isGenerated ?? false) == false)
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

    @Test func theAssetReaderRejectsAnEntryOverTheSizeCap() async throws {
        let oversized = Data(count: 9 * 1_024 * 1_024)
        let bundle = DeckExportBundle(
            document: LexiDeckExportDocument(includesProgress: false, decks: []),
            assetFiles: ["assets/big.m4a": oversized]
        )
        let zipData = try await DeckArchive.makeZipData(for: bundle)

        #expect(DeckArchive.assetReader(for: zipData)("assets/big.m4a") == nil)
    }

    @Test func unzipRecreatesNestedFolders() async throws {
        let bundle = DeckExportBundle(
            document: LexiDeckExportDocument(includesProgress: false, decks: []),
            assetFiles: ["pack/tokens.txt": Data("hello tokens".utf8), "pack/sub/file.txt": Data("nested".utf8)]
        )
        let zipURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).zip")
        try await DeckArchive.makeZipData(for: bundle).write(to: zipURL)
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        try DeckArchive.unzip(zipURL, to: destination)

        #expect(try String(contentsOf: destination.appendingPathComponent("pack/tokens.txt"), encoding: .utf8) == "hello tokens")
        #expect(try String(contentsOf: destination.appendingPathComponent("pack/sub/file.txt"), encoding: .utf8) == "nested")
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
    /// `DeckArchive.assetReader` to open successfully and correctly find
    /// nothing at whatever path a test's manifest claims.
    private func archiveWithNoAssetFiles() async throws -> Data {
        let bundle = DeckExportBundle(
            document: LexiDeckExportDocument(includesProgress: false, decks: []),
            assetFiles: [:]
        )
        return try await DeckArchive.makeZipData(for: bundle)
    }
}
