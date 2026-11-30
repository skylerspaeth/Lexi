//
//  DeckDraft.swift
//  Lexi
//
//  The answers given in the deck wizard (CLAUDE.md §9), as plain values so its
//  pages, defaults and resets can be tested without views.
//

import Foundation

nonisolated struct DeckDraft: Equatable {
    enum Step: Hashable {
        case kind, language, name, features
    }

    /// Nil until the first question is answered.
    private(set) var learnsLanguage: Bool?
    /// The language being learned (nil for "Other"), or, for something else,
    /// the language of the voice (nil for none).
    var languageCode: String?
    var voiceID: String?
    var name = ""
    var emoji = "🌎"
    var generatesAudio = true

    /// The pages this deck's answers call for. The features page is for a
    /// language that has some (every one with a voice does), and for something
    /// else, which can be given a voice. "Other" has neither.
    var steps: [Step] {
        var steps: [Step] = [.kind]
        if learnsLanguage == true { steps.append(.language) }
        if learnsLanguage == false || languageCode != nil { steps.append(.features) }
        steps.append(.name)
        return steps
    }

    func step(after step: Step) -> Step? {
        steps.drop { $0 != step }.dropFirst().first
    }

    /// A change of mind starts the rest over; the same answer keeps it.
    mutating func chooseKind(learnsLanguage: Bool, preferredLanguage: String? = Locale.preferredLanguages.first) {
        guard learnsLanguage != self.learnsLanguage else { return }
        if learnsLanguage {
            self = DeckDraft(learnsLanguage: true)
        } else {
            // Its cards are likely written in the user's own language. Without
            // a voice for that, audio starts off.
            let code = Self.voiceLanguage(forPreferred: preferredLanguage)
            self = DeckDraft(learnsLanguage: false, languageCode: code, emoji: "📚", generatesAudio: code != nil)
        }
    }

    /// Nil is "Other", which has no defaults of its own.
    mutating func chooseLanguage(_ code: String?, deviceRegion: Locale.Region? = Locale.current.region) {
        guard code != languageCode else { return }
        self = DeckDraft(
            learnsLanguage: true,
            languageCode: code,
            name: code.map(Self.deckName) ?? "",
            emoji: code.map { Self.flag(forLanguage: $0, deviceRegion: deviceRegion) } ?? "🌎"
        )
    }

    /// The voice language the deck is created with: none if audio is switched off.
    var voiceLanguageCode: String? {
        generatesAudio ? languageCode : nil
    }

    /// The voice language for a preferred-language identifier like "de-DE", if
    /// there is a voice for it.
    static func voiceLanguage(forPreferred identifier: String?) -> String? {
        guard let identifier, let code = Locale.Language(identifier: identifier).languageCode?.identifier else { return nil }
        // iOS calls Bokmål "nb"; its voice is listed as Norwegian.
        let voiceCode = code == "nb" ? "no" : code
        return VoicePack.languages.contains(voiceCode) ? voiceCode : nil
    }

    /// The language's name alone, without the variant a voice list adds.
    static func deckName(forLanguage code: String) -> String {
        (Locale.current.localizedString(forLanguageCode: code) ?? code).localizedCapitalized
    }

    /// The flag a language's deck starts with. A language with a flag on each
    /// side of the Atlantic takes the one nearer the user, going by the
    /// iPhone's Region setting; an unknown region counts as the Americas.
    static func flag(forLanguage code: String, deviceRegion: Locale.Region?) -> String {
        let isInAmericas = (deviceRegion?.continent?.identifier ?? "019") == "019"
        let region: String? = switch code {
        case "en": isInAmericas ? "US" : "GB"
        case "es": isInAmericas ? "MX" : "ES"
        case "pt": isInAmericas ? "BR" : "PT"
        case "ar": "SA"
        default: Locale.Language(identifier: Locale.Language(identifier: code).maximalIdentifier).region?.identifier
        }
        guard let region, region.count == 2 else { return "🌎" }
        // A flag is the region's two letters as "regional indicator" symbols.
        return String(String.UnicodeScalarView(region.unicodeScalars.compactMap { Unicode.Scalar(0x1F1E6 + $0.value - 65) }))
    }
}
