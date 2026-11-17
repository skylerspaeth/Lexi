//
//  VoicePackStoreTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 10/22/26.
//

import Testing
import Foundation
@testable import Lexi_Languages

@MainActor
struct VoicePackStoreTests {

    @Test func requiredPacksCoverEachDistinctLanguageOfLiveDecks() {
        let decks = [
            Deck(name: "Dutch", emoji: "🇳🇱", voiceLanguageCode: "nl", voiceID: VoicePack.voices(forLanguage: "nl")[0].id),
            Deck(name: "More Dutch", emoji: "🇳🇱", voiceLanguageCode: "nl", voiceID: VoicePack.voices(forLanguage: "nl")[0].id),
            Deck(name: "Norwegian", emoji: "🇳🇴", voiceLanguageCode: "no"),
            Deck(name: "No voice", emoji: "🌎"),
            Deck(name: "Gone", emoji: "🇫🇷", deletedAt: Date(), voiceLanguageCode: "fr"),
            Deck(name: "Unknown", emoji: "🌎", voiceLanguageCode: "xx"),
        ]

        let ids = VoicePackStore.requiredPacks(for: decks).map(\.id)

        #expect(ids == [
            VoicePack.voices(forLanguage: "nl")[0].id,
            VoicePack.defaultPack(forLanguage: "no")!.id,
        ])
    }

    @Test func voicesOfOneKokoroModelNeedItOnce() {
        // Two Mandarin speakers, and two Supertonic languages, share a model.
        let female = VoicePack.voices(forLanguage: "zh").first { $0.gender == .female }!
        let male = VoicePack.voices(forLanguage: "zh").first { $0.gender == .male }!
        #expect(female.modelID == male.modelID)
        #expect(female.id != male.id)

        let decks = [
            Deck(name: "Mandarin", emoji: "🇨🇳", voiceLanguageCode: "zh", voiceID: female.id),
            Deck(name: "More Mandarin", emoji: "🇨🇳", voiceLanguageCode: "zh", voiceID: male.id),
        ]

        #expect(VoicePackStore.requiredPacks(for: decks).map(\.id) == [female.id])
        #expect(VoicePackStore.decks(using: female, in: decks).map(\.name) == ["Mandarin", "More Mandarin"])

        let russian = VoicePack.voices(forLanguage: "ru")[0]
        let turkish = VoicePack.voices(forLanguage: "tr")[0]
        #expect(russian.modelID == turkish.modelID)
        #expect(russian.id != turkish.id)
    }

    @Test func aDecksChosenVoiceIsTheOneItNeeds() {
        let rdh = VoicePack.voices(forLanguage: "nl").first { $0.gender == .male }!.id
        let decks = [
            Deck(name: "Chose", emoji: "🇳🇱", voiceLanguageCode: "nl", voiceID: rdh),
            Deck(name: "Not chosen yet", emoji: "🇳🇱", voiceLanguageCode: "nl"),
            Deck(name: "Wrong language", emoji: "🇳🇴", voiceLanguageCode: "no", voiceID: rdh),
        ]

        let ids = VoicePackStore.requiredPacks(for: decks).map(\.id)

        // A deck that hasn't chosen needs its language's default voice (the
        // same Supertonic model here); a voice for another language is ignored.
        #expect(ids == [rdh, VoicePack.defaultPack(forLanguage: "no")!.id])
    }

    @Test func aLanguageUsesItsFirstVoiceWithoutAChoice() {
        #expect(VoicePack.defaultPack(forLanguage: "nl")?.id == VoicePack.voices(forLanguage: "nl").first?.id)
        #expect(VoicePack.defaultPack(forLanguage: "no")?.id == "vits-piper-no_NO-talesyntese-medium")
        #expect(Deck(name: "Norwegian", emoji: "🇳🇴", voiceLanguageCode: "no").voicePack != nil)
        #expect(Deck(name: "Dutch", emoji: "🇳🇱", voiceLanguageCode: "nl").voicePack != nil)
    }

    @Test func everyVoiceIsUniqueSizedAndShipsASample() {
        #expect(Set(VoicePack.catalog.map(\.id)).count == VoicePack.catalog.count)
        #expect(VoicePack.catalog.allSatisfy { $0.downloadMegabytes > 0 && !$0.license.isEmpty })
        for pack in VoicePack.catalog {
            #expect(pack.sampleURL != nil, "no bundled sample for \(pack.id); run scripts/generate-voice-samples.py")
        }
    }

    @Test func noCatalogVoiceHasAnExcludedLicense() {
        // Non-commercial, share-alike and copyleft voices must never be added.
        let banned = ["NC", "SA", "AGPL", "GPL", "Unknown"]
        for pack in VoicePack.catalog {
            #expect(!banned.contains { pack.license.contains($0) }, "\(pack.id): \(pack.license)")
        }
    }

    @Test func decksUsingAPackAreMatchedByModelAndExcludeDeleted() {
        let pack = VoicePack.voices(forLanguage: "nl")[0]
        let dutch = Deck(name: "Dutch", emoji: "🇳🇱", voiceLanguageCode: "nl", voiceID: pack.id)
        let deleted = Deck(name: "Old Dutch", emoji: "🇳🇱", deletedAt: Date(), voiceLanguageCode: "nl", voiceID: pack.id)
        // Supertonic is one model for all its languages, so German needs it too.
        let german = Deck(name: "German", emoji: "🇩🇪", voiceLanguageCode: "de")
        // Norwegian is a different model, so it doesn't.
        let norwegian = Deck(name: "Norwegian", emoji: "🇳🇴", voiceLanguageCode: "no")

        let using = VoicePackStore.decks(using: pack, in: [dutch, deleted, german, norwegian])

        #expect(using.map(\.name) == ["Dutch", "German"])
    }

    @Test func reconcileDeletesPacksNoDeckNeeds() throws {
        let directory = try makeDirectory()
        let russian = VoicePack.voices(forLanguage: "nl")[0]
        let german = VoicePack.defaultPack(forLanguage: "no")!
        try installFake(russian, in: directory)
        try installFake(german, in: directory)
        try FileManager.default.createDirectory(
            at: directory.appendingPathComponent("vits-piper-retired-voice"),
            withIntermediateDirectories: true
        )
        let store = VoicePackStore(packsDirectory: directory)

        // Russian is still referenced, so nothing is downloaded or kept
        // beyond it.
        store.reconcile(requiredPacks: [russian])

        #expect(store.state(of: russian) == .installed)
        #expect(store.state(of: german) == .notInstalled)
        #expect(store.directory(of: german) == nil)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(remaining == [russian.modelID])
    }

    @Test func reconcileWithNoDecksRemovesEverything() throws {
        let directory = try makeDirectory()
        let russian = VoicePack.voices(forLanguage: "nl")[0]
        try installFake(russian, in: directory)
        let store = VoicePackStore(packsDirectory: directory)

        store.reconcile(requiredPacks: [])

        #expect(store.presentPacks.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    @Test func presentPacksListsInstalledOnes() throws {
        let directory = try makeDirectory()
        let norwegian = VoicePack.defaultPack(forLanguage: "no")!
        try installFake(norwegian, in: directory)

        let store = VoicePackStore(packsDirectory: directory)

        #expect(store.presentPacks.map(\.id) == [norwegian.id])
    }

    @Test func aSharedModelIsListedOnceNoMatterHowManyOfItsVoicesExist() throws {
        let directory = try makeDirectory()
        let kokoro = VoicePack.voices(forLanguage: "es")[0]
        try installFake(kokoro, in: directory)

        let store = VoicePackStore(packsDirectory: directory)

        #expect(store.presentPacks.map(\.modelID) == [kokoro.modelID])
    }

    // MARK: - Helpers

    private func makeDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func installFake(_ pack: VoicePack, in directory: URL) throws {
        let folder = directory.appendingPathComponent(pack.modelID, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data([0]).write(to: folder.appendingPathComponent("model.onnx"))
    }
}
