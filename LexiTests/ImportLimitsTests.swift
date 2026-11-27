//
//  ImportLimitsTests.swift
//  LexiTests
//
//  Files that other people made: crafted archives and manifests must be
//  refused before they can fill memory, escape their folder or leave values
//  in the store that crash the app.
//

import Testing
import Foundation
import SwiftData
@testable import Lexi_Languages

@MainActor
struct ImportLimitsTests {
    // MARK: - Archives

    @Test func aManifestDeclaringAHugeSizeIsRefused() {
        let zip = makeZip([("manifest.json", Data("{}".utf8), declared: 300 * 1_024 * 1_024)])

        #expect(throws: DeckImportError.tooLarge) { try DeckImportService.decodeCards(zip) }
    }

    @Test func anEntryThatInflatesPastItsDeclaredSizeIsRefused() throws {
        let bomb = Data(count: 20 * 1_024 * 1_024)
        let honest = makeZip([("assets/a.m4a", Data(count: 1_000), declared: nil)])
        let zip = makeZip([("assets/a.m4a", bomb, declared: 1_000), ("manifest.json", bomb, declared: 2)])

        #expect(zip.count < 100_000)
        #expect(DeckArchive.assetReader(for: honest)("assets/a.m4a")?.count == 1_000)
        #expect(DeckArchive.assetReader(for: zip)("assets/a.m4a") == nil)
        #expect(throws: DeckImportError.malformedFile) { try DeckImportService.decodeCards(zip) }
    }

    @Test(arguments: ["../escaped.txt", "pack/../../escaped.txt"])
    func unzipRefusesAnEntryOutsideTheDestination(path: String) throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let archive = folder.appending(path: "bad.zip")
        try makeZip([(path, Data("x".utf8), declared: nil)]).write(to: archive)

        #expect(throws: (any Error).self) { try DeckArchive.unzip(archive, to: folder.appending(path: "out")) }
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "escaped.txt").path))
    }

    @Test func aPickedFileStaysReadableAfterTheOriginalIsGone() throws {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).lexideck")
        let bytes = Data((0..<1_000_000).map { UInt8($0 % 251) })
        try bytes.write(to: url)

        let contents = try DeckArchive.contents(of: url)
        try FileManager.default.removeItem(at: url)

        #expect(contents == bytes)
    }

    @Test func clipsThatAddUpPastTheLimitAreRefused() {
        let clip = Int(DeckImportLimits.maxAssetBytes)
        let zip = makeZip([("assets/a.m4a", Data(count: clip), declared: nil)])
        let allowed = Int(DeckImportLimits.maxTotalAssetBytes) / clip
        let asset = ExportedCardAsset(id: UUID(), kind: .audio, fileName: "assets/a.m4a", mimeType: nil)
        func deck(cards: Int) -> LexiDeckExportDocument {
            document((0..<cards).map { _ in card(assets: [asset]) })
        }

        #expect(throws: Never.self) { try DeckImportService.validate(deck(cards: allowed), archiveData: zip) }
        #expect(throws: DeckImportError.tooLarge) {
            try DeckImportService.validate(deck(cards: allowed + 1), archiveData: zip)
        }
    }

    // MARK: - Manifests

    @Test func tooManyCardsOrTooLongATextIsRefused() {
        let longest = String(repeating: "a", count: DeckImportLimits.maxTextLength)
        #expect(throws: Never.self) { try DeckImportService.validate(document([card(front: longest)])) }
        #expect(throws: DeckImportError.tooLarge) {
            try DeckImportService.validate(document([card(front: longest + "a")]))
        }
        #expect(throws: DeckImportError.tooLarge) {
            try DeckImportService.validate(document(Array(repeating: card(), count: DeckImportLimits.maxCards + 1)))
        }

        func cards(_ entries: [NewCardEntry]) -> LexiCardsDocument {
            LexiCardsDocument(cardSpecVersion: lexiCardSpecVersion, cards: entries)
        }
        #expect(throws: DeckImportError.tooLarge) {
            try DeckImportService.validateCards(cards([NewCardEntry(frontText: "a", note: longest + "a")]))
        }
        #expect(throws: DeckImportError.tooLarge) {
            try DeckImportService.validateCards(
                cards(Array(repeating: NewCardEntry(frontText: "a"), count: DeckImportLimits.maxCards + 1))
            )
        }
    }

    @Test(arguments: [-1.0, 1e300])
    func aNumberOutOfRangeIsRefused(value: Double) {
        var clip = ExportedCardAsset(id: UUID(), kind: .audio, fileName: "assets/a.m4a", mimeType: nil)
        clip.durationSeconds = value
        #expect(throws: DeckImportError.malformedFile) {
            try DeckImportService.validate(document([card(assets: [clip])]))
        }
        #expect(throws: DeckImportError.malformedFile) {
            try DeckImportService.validate(document([card(events: [event(duration: value)])]))
        }
        #expect(throws: DeckImportError.malformedFile) {
            let state = ReviewStateSnapshot(phase: .review, stability: value)
            try DeckImportService.validate(document([card(events: [event(state: state)])]))
        }
    }

    /// The largest numbers that are let in must be harmless to everything that
    /// later computes with them.
    @Test(arguments: ReviewPhase.allCases)
    func theLargestAllowedNumbersCanBePracticed(phase: ReviewPhase) throws {
        let most = Int(DeckImportLimits.numberRange.upperBound)
        let state = ReviewStateSnapshot(
            phase: phase, dueAt: .distantPast, learningStepIndex: most, stability: Double(most),
            difficulty: Double(most), elapsedDays: most, scheduledDays: most, reps: most, lapses: most,
            lastReviewedAt: .distantPast
        )
        let exported = document([card(events: Array(repeating: event(duration: Double(most), state: state), count: 3))])
        try DeckImportService.validate(exported)
        let context = ModelContext(try LexiModelContainer.make(isStoredInMemoryOnly: true))
        let deck = try DeckImportService.importDeck(
            from: exported.decks[0], name: "Big", emoji: "🐘", includeProgress: true, in: context
        )
        let card = try #require(try context.fetch(FetchDescriptor<Card>()).first)
        let reviewState = try #require(try context.fetch(FetchDescriptor<ReviewState>()).first)
        let events = try context.fetch(FetchDescriptor<ReviewEvent>())

        #expect(PracticeStatsService.timeSpentMinutes(reviewEvents: events, deck: deck, range: .allTime) == most / 20)
        for rating in ReviewRating.allCases {
            let input = ReviewSchedulingInput(deckID: deck.id, cardID: card.id, currentState: reviewState.snapshot)
            if let due = try? FSRSSchedulerService().previewDueDate(input: input, rating: rating) {
                _ = ReviewIntervalFormatter.string(from: .now, to: due)
            }
        }
        _ = ReviewDebugMetricsService.metrics(for: reviewState)
        try ReviewSessionService.recordReview(
            card: card, reviewState: reviewState, rating: .good, duration: 1, in: context
        )
    }

    // MARK: - Helpers

    private func card(
        front: String = "a",
        assets: [ExportedCardAsset] = [],
        events: [ExportedReviewEvent] = []
    ) -> ExportedCard {
        ExportedCard(
            id: UUID(), frontText: front, backText: nil, slotValues: [], note: "",
            createdAt: .now, updatedAt: .now, assets: assets, reviewEvents: events
        )
    }

    private func event(duration: Double = 1, state: ReviewStateSnapshot? = nil) -> ExportedReviewEvent {
        ExportedReviewEvent(
            rating: .good, schedulerKind: .fsrs, reviewedAt: .now, elapsedDays: 0,
            durationSeconds: duration, resultingState: state
        )
    }

    private func document(_ cards: [ExportedCard]) -> LexiDeckExportDocument {
        LexiDeckExportDocument(includesProgress: true, decks: [ExportedDeck(
            id: UUID(), name: "D", emoji: "🐘", labelSlots: [], createdAt: .now, updatedAt: .now, cards: cards
        )])
    }

    /// A deflated zip written by hand, so an entry can have any path and can
    /// declare (`declared`) a size other than the one it inflates to.
    private func makeZip(_ entries: [(path: String, data: Data, declared: Int?)]) -> Data {
        var zip = Data()
        var directory = Data()
        func le16(_ value: Int) -> Data { withUnsafeBytes(of: UInt16(value).littleEndian) { Data($0) } }
        func le32(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(value).littleEndian) { Data($0) } }

        for entry in entries {
            let name = Data(entry.path.utf8)
            let packed = (try? (entry.data as NSData).compressed(using: .zlib) as Data) ?? Data()
            // Method 8 (deflate), no time or checksum, then both sizes and the name's length.
            let common = le16(20) + le16(0) + le16(8) + le32(0) + le32(0)
                + le32(packed.count) + le32(entry.declared ?? entry.data.count) + le16(name.count) + le16(0)
            directory += le32(0x0201_4b50) + le16(20) + common + le16(0) + le16(0) + le16(0) + le32(0)
                + le32(zip.count) + name
            zip += le32(0x0403_4b50) + common + name + packed
        }

        let end = le32(0x0605_4b50) + le32(0) + le16(entries.count) + le16(entries.count)
            + le32(directory.count) + le32(zip.count) + le16(0)
        return zip + directory + end
    }
}
