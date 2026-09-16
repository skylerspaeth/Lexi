//
//  HighlightedText.swift
//  Lexi
//

import SwiftUI

/// Renders `text`, coloring any substring that case-insensitively matches one of `highlightWords`.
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
        let lowercasedText = text.lowercased()

        for word in highlightWords where !word.isEmpty {
            var searchStart = lowercasedText.startIndex
            while let range = lowercasedText.range(of: word, range: searchStart..<lowercasedText.endIndex) {
                if let attributedRange = Range(range, in: attributed) {
                    attributed[attributedRange].foregroundColor = highlightColor
                }
                searchStart = range.upperBound
            }
        }

        return attributed
    }
}
