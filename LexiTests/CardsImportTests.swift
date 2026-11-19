//
//  CardsImportTests.swift
//  LexiTests
//

import Testing
import Foundation
import SwiftData
import ZIPFoundation
@testable import Lexi_Languages

@MainActor
struct CardsImportTests {

    @Test func aCardsFileDecodesAndValidates() throws {
        let zip = try cardsZip(#"{"cardSpecVersion": 2, "cards": [{"frontText": "la pelota", "backText": "ball"}, {"frontText": "hola"}]}"#)
        let document = try DeckImportService.decodeCards(zip)
        try DeckImportService.validateCards(document)

        #expect(document.cards.map(\.frontText) == ["la pelota", "hola"])
        #expect(document.cards[0].backText == "ball")
        #expect(document.cards[1].backText == nil)
        #expect(document.cards[1].note == nil)
    }

    @Test func versionsOutsideTheCardSpecWindowAreRefused() throws {
        func document(version: Int) -> LexiCardsDocument {
            LexiCardsDocument(cardSpecVersion: version, cards: [NewCardEntry(frontText: "a")])
        }

        try DeckImportService.validateCards(document(version: lexiOldestSupportedCardSpecVersion))
        try DeckImportService.validateCards(document(version: lexiCardSpecVersion))
        #expect(throws: DeckImportError.unsupportedSpecVersion(found: lexiCardSpecVersion + 1)) {
            try DeckImportService.validateCards(document(version: lexiCardSpecVersion + 1))
        }
        #expect(throws: DeckImportError.unsupportedSpecVersion(found: 0)) {
            try DeckImportService.validateCards(document(version: 0))
        }
    }

    @Test func aSupportedDeckHoldingCardsOfAnUnknownCardSpecIsRefused() throws {
        func document(cardSpecVersion: Int) -> LexiDeckExportDocument {
            var card = ExportedCard(id: UUID(), frontText: "a", backText: "b", slotValues: [], note: "", createdAt: .now, updatedAt: .now)
            card.specVersion = cardSpecVersion
            return LexiDeckExportDocument(includesProgress: false, decks: [
                ExportedDeck(id: UUID(), name: "D", emoji: "🇷🇺", labelSlots: [], createdAt: .now, updatedAt: .now, cards: [card])
            ])
        }

        try DeckImportService.validate(document(cardSpecVersion: lexiCardSpecVersion))
        #expect(throws: DeckImportError.unsupportedSpecVersion(found: lexiCardSpecVersion + 1)) {
            try DeckImportService.validate(document(cardSpecVersion: lexiCardSpecVersion + 1))
        }
    }

    @Test func aFileWithNoCardsIsRefused() throws {
        #expect(throws: DeckImportError.noCardsInFile) {
            try DeckImportService.validateCards(LexiCardsDocument(cardSpecVersion: lexiCardSpecVersion, cards: []))
        }
    }

    @Test func malformedFilesAreRefused() throws {
        #expect(throws: DeckImportError.malformedFile) {
            try DeckImportService.decodeCards(Data("not a zip".utf8))
        }
        let missingFront = try cardsZip(#"{"cardSpecVersion": 2, "cards": [{"backText": "ball"}]}"#)
        #expect(throws: DeckImportError.malformedFile) {
            try DeckImportService.decodeCards(missingFront)
        }
    }

    @Test func importingOnlyAddsTheSelectedCardsAsNewOnes() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", in: context)

        let added = try DeckImportService.importCards(
            [NewCardEntry(frontText: " la pelota ", backText: "ball", note: "n"), NewCardEntry(frontText: "  "), NewCardEntry(frontText: "hola")],
            into: deck,
            in: context
        )

        #expect(added == 2)
        let cards = try context.fetch(FetchDescriptor<Card>()).sorted { $0.frontText < $1.frontText }
        #expect(cards.map(\.frontText) == ["hola", "la pelota"])
        #expect(cards[1].backText == "ball")
        #expect(cards[1].note == "n")
        let states = try context.fetch(FetchDescriptor<ReviewState>())
        #expect(states.count == 2)
        #expect(states.allSatisfy { $0.phase == .new })
    }

    /// The promise made to the user: adding a batch to a long-running deck changes none of what is already there.
    @Test func importingLeavesEverythingAlreadyInTheDeckUntouched() throws {
        let context = try makeContext()
        let deck = try LexiDataService.createDeck(name: "Spanish", emoji: "🇪🇸", voiceLanguageCode: "es", in: context)
        let other = try LexiDataService.createDeck(name: "Russian", emoji: "🇷🇺", in: context)
        try LexiDataService.setActiveDeck(other, in: context)

        let existing = try (1...5).map { try LexiDataService.createCard(front: "word \($0)", back: "meaning \($0)", deck: deck, in: context) }
        let states = try context.fetch(FetchDescriptor<ReviewState>())
        for state in states {
            state.phase = .review
            state.stability = 12.5
            state.reps = 4
            state.dueAt = Date(timeIntervalSince1970: 2_000_000_000)
        }
        try context.save()

        func snapshot() throws -> [String] {
            let cards = try context.fetch(FetchDescriptor<Card>()).filter { existing.map(\.id).contains($0.id) }
            let states = try context.fetch(FetchDescriptor<ReviewState>()).filter { existing.map(\.id).contains($0.cardID) }
            return (cards.sorted { $0.id.uuidString < $1.id.uuidString }.map {
                "\($0.id) \($0.frontText) \($0.backText ?? "") \($0.note) \($0.updatedAt.timeIntervalSince1970) \($0.deletedAt != nil)"
            } + states.sorted { $0.id.uuidString < $1.id.uuidString }.map {
                "\($0.id) \($0.phase) \($0.stability ?? 0) \($0.reps) \($0.dueAt?.timeIntervalSince1970 ?? 0) \($0.updatedAt.timeIntervalSince1970)"
            } + ["\(deck.name) \(deck.emoji) \(deck.voiceLanguageCode ?? "") \(deck.id)"])
        }
        let before = try snapshot()
        let activeBefore = try LexiDataService.settings(in: context).activeDeckID

        // Same fronts as existing cards on purpose: the app adds them as new cards and never merges.
        try DeckImportService.importCards(
            (1...50).map { NewCardEntry(frontText: "word \($0)", backText: "new \($0)") },
            into: deck,
            in: context
        )

        #expect(try snapshot() == before)
        #expect(try LexiDataService.settings(in: context).activeDeckID == activeBefore)
        #expect(try context.fetch(FetchDescriptor<Card>()).count == 55)
        #expect(try context.fetch(FetchDescriptor<ReviewState>()).filter { $0.phase == .new }.count == 50)
    }

    /// Run once per interface language (`-testLanguage ru`); the mixed number/name stringsdict formats must resolve in each.
    @Test func theAdditiveCaptionAndButtonAgreeWithTheCount() {
        let isRussian = Bundle.main.preferredLocalizations.first == "ru"
        let expected: [Int: (caption: String, button: String)] = isRussian
            ? [1: ("Будет добавлена 1 новая карточка в колоду «Испанский».", "Добавить 1 карточку"),
               2: ("Будут добавлены 2 новые карточки в колоду «Испанский».", "Добавить 2 карточки"),
               5: ("Будет добавлено 5 новых карточек в колоду «Испанский».", "Добавить 5 карточек"),
               11: ("Будет добавлено 11 новых карточек в колоду «Испанский».", "Добавить 11 карточек"),
               21: ("Будет добавлена 21 новая карточка в колоду «Испанский».", "Добавить 21 карточку"),
               22: ("Будут добавлены 22 новые карточки в колоду «Испанский».", "Добавить 22 карточки"),
               25: ("Будет добавлено 25 новых карточек в колоду «Испанский».", "Добавить 25 карточек")]
            : [1: ("Adds 1 new card to “Испанский”.", "Add 1 Card"),
               2: ("Adds 2 new cards to “Испанский”.", "Add 2 Cards"),
               48: ("Adds 48 new cards to “Испанский”.", "Add 48 Cards")]
        for (count, strings) in expected {
            #expect(AppStrings.importCardsCaption(count: count, deckName: "Испанский").hasPrefix(strings.caption))
            #expect(AppStrings.importCardsAddTitle(count) == strings.button)
        }
    }

    private func makeContext() throws -> ModelContext {
        ModelContext(try LexiModelContainer.make(isStoredInMemoryOnly: true))
    }

    private func cardsZip(_ manifest: String) throws -> Data {
        let data = Data(manifest.utf8)
        let archive = try Archive(accessMode: .create)
        try archive.addEntry(with: "manifest.json", type: .file, uncompressedSize: Int64(data.count), provider: { position, size in
            data.subdata(in: Int(position) ..< Int(position) + size)
        })
        return archive.data ?? Data()
    }
}
