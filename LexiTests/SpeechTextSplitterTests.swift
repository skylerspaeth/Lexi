//
//  SpeechTextSplitterTests.swift
//  LexiTests
//
//  Created by Skyler Spaeth on 10/14/26.
//

import Testing
@testable import Lexi_Languages

struct SpeechTextSplitterTests {
    private func split(_ text: String) -> [SpeechTextSplitter.Segment] {
        SpeechTextSplitter.segments(from: text)
    }

    @Test func splitsOrdinarySentences() {
        #expect(split("Привет. Как дела? Хорошо!") == [
            .init(text: "Привет.", pauseUnits: 1),
            .init(text: "Как дела?", pauseUnits: 1),
            .init(text: "Хорошо!", pauseUnits: 1),
        ])
    }

    @Test func ellipsisIsACollapsedLongerPause() {
        #expect(split("Hello... world") == [
            .init(text: "Hello.", pauseUnits: 2),
            .init(text: "world.", pauseUnits: 1),
        ])
        #expect(split("Hello… world") == split("Hello... world"))
        #expect(split("Hello. . . world") == split("Hello... world"))
    }

    @Test func manyDotsDoNotStackPauses() {
        #expect(split("Hello...... world") == split("Hello... world"))
    }

    @Test func dotsAfterAFullStopFoldIntoOneEllipsis() {
        #expect(split("One. ... Two") == [
            .init(text: "One.", pauseUnits: 2),
            .init(text: "Two.", pauseUnits: 1),
        ])
    }

    @Test func leadingDotsAreDropped() {
        #expect(split("... Hello") == [.init(text: "Hello.", pauseUnits: 1)])
    }

    @Test func mixedQuestionAndExclamationKeepsOneMark() {
        #expect(split("Really?! Yes") == [
            .init(text: "Really?", pauseUnits: 1),
            .init(text: "Yes.", pauseUnits: 1),
        ])
    }

    @Test func dotsInsideNumbersAndWordsDoNotSplit() {
        #expect(split("Pi is 3.14 roughly") == [.init(text: "Pi is 3.14 roughly.", pauseUnits: 1)])
        #expect(split("see example.com now") == [.init(text: "see example.com now.", pauseUnits: 1)])
    }

    @Test func chineseAndJapaneseMarksSplitWithoutSpaces() {
        #expect(split("你好。我叫晓妮！你呢？") == [
            .init(text: "你好。", pauseUnits: 1),
            .init(text: "我叫晓妮！", pauseUnits: 1),
            .init(text: "你呢？", pauseUnits: 1),
        ])
        #expect(split("こんにちは。ゆいです。") == [
            .init(text: "こんにちは。", pauseUnits: 1),
            .init(text: "ゆいです。", pauseUnits: 1),
        ])
    }

    @Test func hindiAndArabicMarksSplit() {
        #expect(split("नमस्ते। मेरा नाम प्रिया है।") == [
            .init(text: "नमस्ते।", pauseUnits: 1),
            .init(text: "मेरा नाम प्रिया है।", pauseUnits: 1),
        ])
        #expect(split("مرحباً. كيف حالك؟ جيد") == [
            .init(text: "مرحباً.", pauseUnits: 1),
            .init(text: "كيف حالك؟", pauseUnits: 1),
            .init(text: "جيد.", pauseUnits: 1),
        ])
    }

    @Test func newlinesSeparateSentences() {
        #expect(split("first line\nsecond line") == [
            .init(text: "first line.", pauseUnits: 1),
            .init(text: "second line.", pauseUnits: 1),
        ])
    }

    @Test func emptyAndPunctuationOnlyTextHasNoSegments() {
        #expect(split("").isEmpty)
        #expect(split("   ").isEmpty)
        #expect(split("...").isEmpty)
    }
}
