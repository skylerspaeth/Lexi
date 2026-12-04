//
//  HighlightedText.swift
//  Lexi
//

import SwiftUI

/// Renders `text`, coloring any substring that matches one of `highlightWords` by `searchKey`
/// (ignoring case and Cyrillic stress marks).
struct HighlightedText: View {
    private let text: String
    private let highlightWords: [String]
    private let highlightColor: Color

    init(_ text: String, highlighting highlightWords: [String], color: Color = .accentColor) {
        self.text = text
        self.highlightWords = highlightWords
        self.highlightColor = color
    }

    var body: some View {
        Text(attributedString)
    }

    private var attributedString: AttributedString {
        var attributed = AttributedString(text)

        // The text's search key, each character with the one of `text` it came from, so a match
        // found without stress marks (the way the search finds it) colors the stressed letters.
        var key: [Character] = []
        var origins: [String.Index] = []
        for index in text.indices {
            for character in String(text[index]).searchKey {
                key.append(character)
                origins.append(index)
            }
        }

        for word in highlightWords.map({ Array($0.searchKey) }) where !word.isEmpty {
            var start = 0
            while let match = key[start...].firstRange(of: word) {
                let range = origins[match.lowerBound]..<text.index(after: origins[match.upperBound - 1])
                if let attributedRange = Range(range, in: attributed) {
                    attributed[attributedRange].foregroundColor = highlightColor
                }
                start = match.upperBound
            }
        }

        return attributed
    }
}
