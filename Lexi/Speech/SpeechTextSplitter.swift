//
//  SpeechTextSplitter.swift
//  Lexi
//
//  Created by Skyler Spaeth on 10/14/26.
//

import Foundation

/// Cuts text into sentences so each can be synthesized on its own, with a
/// pause chosen by the caller between them. The voice model only sees one
/// sentence at a time and knows nothing about pauses, so without this a run
/// of sentences is spoken back to back, and stacked dots ("...") are just
/// noise to its text-to-phoneme step that can even speed the speech up.
nonisolated enum SpeechTextSplitter {
    struct Segment: Equatable, Sendable {
        /// The sentence, ending in a single full stop, question mark or
        /// exclamation mark, in the text's own script ("。" stays "。").
        var text: String
        /// How many pause lengths follow it: 1 after an ordinary sentence,
        /// 2 after an ellipsis. Pauses add up if several are written.
        var pauseUnits: Double
    }

    static let sentencePause: Double = 1
    static let ellipsisPause: Double = 2

    static func segments(from text: String) -> [Segment] {
        var segments: [Segment] = []
        var current = ""
        let characters = Array(text)
        var index = 0

        func finish(pause: Double) {
            var sentence = current.trimmingCharacters(in: .whitespacesAndNewlines)
            current = ""
            guard !sentence.isEmpty else { return }

            // Give every sentence a closing mark so the voice ends it the
            // same way whether or not it was written with one.
            if let last = sentence.last, !isTerminator(last) { sentence.append(".") }

            // Punctuation with nothing to say (a stray "..." after a full
            // stop) just lengthens the pause before it.
            guard sentence.contains(where: { $0.isLetter || $0.isNumber }) else {
                if !segments.isEmpty { segments[segments.count - 1].pauseUnits += pause }
                return
            }
            segments.append(Segment(text: sentence, pauseUnits: pause))
        }

        while index < characters.count {
            let character = characters[index]

            if character == "\n" {
                finish(pause: sentencePause)
                index += 1
                continue
            }

            guard isTerminator(character) else {
                current.append(character)
                index += 1
                continue
            }

            // Take the whole run of terminators, allowing spaces inside it
            // (". . ."), so "?!" and "..." each count once.
            var run = [character]
            var end = index + 1
            while end < characters.count, isTerminator(characters[end]) || characters[end] == " " {
                if isTerminator(characters[end]) { run.append(characters[end]) }
                end += 1
            }

            // A "." inside a word or number ("3.14") isn't a sentence end, but
            // Chinese and Japanese marks are: those languages use no spaces.
            let atBoundary = end >= characters.count || characters[end].isWhitespace
                || (end > index + 1 && characters[end - 1] == " ")
                || run.contains(where: spacelessMarks.contains)
            guard atBoundary else {
                current.append(contentsOf: run)
                index = end
                continue
            }

            let isEllipsis = run.contains("…") || run.filter(fullStops.contains).count >= 2
            let closing = run.first { questionMarks.contains($0) || exclamationMarks.contains($0) }
                ?? run.first(where: fullStops.contains) ?? "."
            current.append(closing)
            finish(pause: isEllipsis ? ellipsisPause : sentencePause)
            index = end
        }

        // Text that ends without punctuation is still a sentence.
        if !current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            finish(pause: sentencePause)
        }
        return segments
    }

    // Latin, Chinese and Japanese (full width), Devanagari, Arabic.
    private static let fullStops: Set<Character> = [".", "。", "।"]
    private static let questionMarks: Set<Character> = ["?", "？", "؟"]
    private static let exclamationMarks: Set<Character> = ["!", "！"]
    private static let spacelessMarks: Set<Character> = ["。", "？", "！"]

    private static func isTerminator(_ character: Character) -> Bool {
        character == "…" || fullStops.contains(character) || questionMarks.contains(character)
            || exclamationMarks.contains(character)
    }
}
