//
//  DeckDraftTests.swift
//  LexiTests
//

import Testing
import Foundation
@testable import Lexi_Languages

struct DeckDraftTests {
    private let america = Locale.Region("US")
    private let europe = Locale.Region("DE")

    private func draft(learning code: String?) -> DeckDraft {
        var draft = DeckDraft()
        draft.chooseKind(learnsLanguage: true)
        draft.chooseLanguage(code, deviceRegion: america)
        return draft
    }

    @Test func aLanguageWithAVoiceAsksAboutFeatures() {
        let russian = draft(learning: "ru")
        #expect(russian.steps == [.kind, .language, .features, .name])
        #expect(russian.step(after: .features) == .name)
        #expect(russian.step(after: .name) == nil)
        #expect(russian.name == DeckDraft.deckName(forLanguage: "ru"))
        #expect(russian.emoji == "🇷🇺")
        #expect(russian.voiceLanguageCode == "ru")
    }

    @Test func anOtherLanguageHasNoDefaultsOrFeatures() {
        let other = draft(learning: nil)
        #expect(other.steps == [.kind, .language, .name])
        #expect(other.step(after: .name) == nil)
        #expect(other.name.isEmpty)
        #expect(other.emoji == "🌎")
        #expect(other.voiceLanguageCode == nil)
    }

    @Test func somethingElseSkipsTheLanguageQuestion() {
        var draft = DeckDraft()
        draft.chooseKind(learnsLanguage: false, preferredLanguage: "de-DE")

        #expect(draft.steps == [.kind, .features, .name])
        #expect(draft.name.isEmpty)
        #expect(draft.emoji == "📚")
        // It starts with a voice in the user's language, which can be refused.
        #expect(draft.voiceLanguageCode == "de")
        draft.generatesAudio = false
        #expect(draft.voiceLanguageCode == nil)
        #expect(draft.steps == [.kind, .features, .name])
    }

    @Test func somethingElseWithoutAVoiceForTheUsersLanguageStartsWithAudioOff() {
        var draft = DeckDraft()
        draft.chooseKind(learnsLanguage: false, preferredLanguage: "tlh")

        #expect(draft.languageCode == nil)
        #expect(!draft.generatesAudio)
        // Switched on and given a language, it gets that voice.
        draft.generatesAudio = true
        draft.languageCode = "de"
        #expect(draft.voiceLanguageCode == "de")
    }

    @Test func aPreferredLanguageIsMatchedToItsVoices() {
        let match = { DeckDraft.voiceLanguage(forPreferred: $0) }
        #expect(match("pt-BR") == "pt")
        #expect(match("zh-Hans-CN") == "zh")
        #expect(match("nb-NO") == "no")
        // The Norwegian voice is Bokmål, so Nynorsk gets no guess.
        #expect(match("nn-NO") == nil)
        #expect(match("tlh") == nil)
        #expect(match(nil) == nil)
    }

    @Test func switchingAudioOffLeavesTheDeckWithoutAVoice() {
        var russian = draft(learning: "ru")
        russian.generatesAudio = false
        #expect(russian.voiceLanguageCode == nil)
        // The language is still known, so audio can be switched back on.
        #expect(russian.steps.contains(.features))
    }

    @Test func repeatingAnAnswerKeepsEditsAndChangingItStartsOver() {
        var draft = draft(learning: "ru")
        draft.name = "Мои слова"
        draft.generatesAudio = false

        draft.chooseKind(learnsLanguage: true)
        draft.chooseLanguage("ru", deviceRegion: america)
        #expect(draft.name == "Мои слова")
        #expect(!draft.generatesAudio)

        draft.chooseLanguage("ja", deviceRegion: america)
        #expect(draft.name == DeckDraft.deckName(forLanguage: "ja"))
        #expect(draft.generatesAudio)

        draft.chooseLanguage(nil, deviceRegion: america)
        #expect(draft.name.isEmpty)
        #expect(draft.emoji == "🌎")

        draft.chooseKind(learnsLanguage: false, preferredLanguage: "de-DE")
        #expect(draft.languageCode == "de")
        #expect(draft.emoji == "📚")
    }

    @Test func aDeckNameLeavesOutTheVoiceVariant() {
        #expect(!DeckDraft.deckName(forLanguage: "zh").contains("("))
        #expect(!DeckDraft.deckName(forLanguage: "no").contains("("))
    }

    @Test func flagsOnBothSidesOfTheAtlanticFollowTheRegion() {
        let flags = { (region: Locale.Region?) in
            ["en", "es", "pt"].map { DeckDraft.flag(forLanguage: $0, deviceRegion: region) }
        }
        #expect(flags(america) == ["🇺🇸", "🇲🇽", "🇧🇷"])
        #expect(flags(Locale.Region("AR")) == ["🇺🇸", "🇲🇽", "🇧🇷"])
        #expect(flags(europe) == ["🇬🇧", "🇪🇸", "🇵🇹"])
        #expect(flags(Locale.Region("JP")) == ["🇬🇧", "🇪🇸", "🇵🇹"])
        // Unknown counts as the Americas.
        #expect(flags(nil) == ["🇺🇸", "🇲🇽", "🇧🇷"])
    }

    @Test func everyOtherLanguageHasItsOwnFlagAnywhere() {
        let expected = [
            "ar": "🇸🇦", "de": "🇩🇪", "fr": "🇫🇷", "hi": "🇮🇳", "hu": "🇭🇺", "it": "🇮🇹", "ja": "🇯🇵", "ko": "🇰🇷",
            "nl": "🇳🇱", "no": "🇳🇴", "ru": "🇷🇺", "sq": "🇦🇱", "sv": "🇸🇪", "tr": "🇹🇷", "zh": "🇨🇳"
        ]
        for region in [america, europe, nil] {
            for code in VoicePack.languages where !["en", "es", "pt"].contains(code) {
                #expect(DeckDraft.flag(forLanguage: code, deviceRegion: region) == expected[code], "\(code)")
            }
        }
    }
}
