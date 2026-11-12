//
//  VoiceLanguageDetectorTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 10/16/26.
//

import Testing
@testable import Lexi_Languages

struct VoiceLanguageDetectorTests {
    private func detect(_ name: String) -> String? {
        VoiceLanguageDetector.language(in: name)
    }

    @Test func findsALanguageNamedAnywhereInTheDeckName() {
        #expect(detect("Dutch") == "nl")
        #expect(detect("My Dutch words") == "nl")
        #expect(detect("Learning Italian for travel") == "it")
        #expect(detect("german") == "de")
        #expect(detect("FRENCH 101") == "fr")
    }

    @Test func findsTheLanguageUnderItsOwnName() {
        #expect(detect("日本語") == "ja")
        #expect(detect("Español") == "es")
        #expect(detect("Português") == "pt")
        #expect(detect("Deutsch lernen") == "de")
        #expect(detect("svenska") == "sv")
    }

    @Test func ignoresAccentsAndCase() {
        #expect(detect("ESPANOL basico") == "es")
        #expect(detect("portugues") == "pt")
    }

    @Test func chineseIsFoundUnderItsCommonNames() {
        #expect(detect("Mandarin basics") == "zh")
        #expect(detect("Chinese") == "zh")
        #expect(detect("我的中文") == "zh")
    }

    @Test func theEarliestMentionWins() {
        #expect(detect("Spanish and French") == "es")
        #expect(detect("French vs Spanish") == "fr")
    }

    @Test func aLanguageInsideAnotherWordIsNotAMatch() {
        #expect(detect("Prussian history") == nil)
    }

    @Test func plainsNamesAndEmptyTextHaveNoLanguage() {
        #expect(detect("Groceries") == nil)
        #expect(detect("") == nil)
        #expect(detect("   ") == nil)
    }

    @Test func onlyConsidersTheLanguagesItIsGiven() {
        #expect(VoiceLanguageDetector.language(in: "Russian", among: ["de", "fr"]) == nil)
        #expect(VoiceLanguageDetector.language(in: "Russian and German", among: ["de", "fr"]) == "de")
    }
}
