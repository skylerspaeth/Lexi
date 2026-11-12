//
//  VoiceLanguageDetector.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/16/26.
//

import Foundation

/// Finds a voice language mentioned in a deck's name ("Russian", "Learning
/// español"), so new decks can start with the right voice already chosen.
nonisolated enum VoiceLanguageDetector {
    /// Names that aren't just the language's own name in some language.
    private static let extraNames: [String: [String]] = [
        "zh": ["mandarin", "chinese", "中文", "汉语", "普通话"],
    ]

    /// The base language code of the earliest language named in `deckName`, if any.
    static func language(in deckName: String, among languages: [String] = VoicePack.languages) -> String? {
        let text = normalized(deckName)
        guard !text.isEmpty else { return nil }

        var best: (language: String, position: Int)?
        for language in languages {
            for name in names(for: language) {
                guard let range = firstMatch(of: name, in: text) else { continue }
                let position = text.distance(from: text.startIndex, to: range.lowerBound)
                if best == nil || position < best!.position {
                    best = (language, position)
                }
            }
        }
        return best?.language
    }

    /// The first place `name` appears at the start of a word, so "Russian"
    /// is found in "Russian words" and "Russians" but not in "Prussian".
    /// Scripts without spaces between words ("中文") match anywhere.
    private static func firstMatch(of name: String, in text: String) -> Range<String.Index>? {
        var searchStart = text.startIndex
        while let range = text.range(of: name, range: searchStart..<text.endIndex) {
            let startsWord = range.lowerBound == text.startIndex
                || !isASCIILetter(text[text.index(before: range.lowerBound)])
                || !isASCIILetter(name.first!)
            if startsWord { return range }
            searchStart = text.index(after: range.lowerBound)
        }
        return nil
    }

    private static func isASCIILetter(_ character: Character) -> Bool {
        character.isASCII && character.isLetter
    }

    /// The language's name in English, in the user's language, and in the
    /// language itself, since a deck may be named in any of them.
    private static func names(for language: String) -> [String] {
        let locales = [Locale(identifier: "en"), Locale.current, Locale(identifier: language)]
        let own = locales.compactMap { $0.localizedString(forLanguageCode: language) }
        return Set((own + (extraNames[language] ?? [])).map(normalized).filter { !$0.isEmpty }).sorted()
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
