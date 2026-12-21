import Foundation
import Testing

@testable import Core

@Suite struct TimedTextSegmenterTests {
    private typealias Timing = TimedTextSegmenter.Timing

    private func texts(_ results: [TranscriptionResult]) -> [String] {
        results.map { String($0.text.characters) }
    }

    @Test func splitsAtSentenceTerminators() {
        let results = TimedTextSegmenter.segments(
            text: "Hello world. How are you?",
            timings: [
                Timing(word: "▁Hello", startTime: 0.0, endTime: 0.4),
                Timing(word: "▁world", startTime: 0.4, endTime: 0.8),
                Timing(word: "▁How", startTime: 1.0, endTime: 1.2),
                Timing(word: "▁are", startTime: 1.2, endTime: 1.4),
                Timing(word: "▁you", startTime: 1.4, endTime: 1.6),
            ],
            duration: 2
        )

        #expect(texts(results) == ["Hello world.", "How are you?"])
        #expect(results.map(\.startTime) == [0.0, 1.0])
        #expect(results.map(\.endTime) == [0.8, 1.6])
        #expect(results.allSatisfy { $0.kind == .final })
    }

    @Test func splitsJapaneseWithoutSpacesAndKeepsUntimedPunctuation() {
        let results = TimedTextSegmenter.segments(
            text: "こんにちは。よろしくお願いします。",
            timings: [
                Timing(word: "こんにちは", startTime: 0.0, endTime: 1.0),
                Timing(word: "よろしく", startTime: 1.5, endTime: 2.0),
                Timing(word: "お願いします", startTime: 2.0, endTime: 3.0),
            ],
            duration: 3
        )

        #expect(texts(results) == ["こんにちは。", "よろしくお願いします。"])
        #expect(results[1].words.map { String($0.text.characters) } == ["よろしく", "お願いします。"])
    }

    @Test func splitsAtLongPauses() {
        let results = TimedTextSegmenter.segments(
            text: "first part second part",
            timings: [
                Timing(word: "first", startTime: 0.0, endTime: 0.3),
                Timing(word: "part", startTime: 0.3, endTime: 0.6),
                Timing(word: "second", startTime: 2.0, endTime: 2.3),
                Timing(word: "part", startTime: 2.3, endTime: 2.6),
            ],
            duration: 3
        )

        #expect(texts(results) == ["first part", "second part"])
    }

    @Test func usesGivenPauseThreshold() {
        let timings = [
            Timing(word: "first", startTime: 0.0, endTime: 0.3),
            Timing(word: "part", startTime: 0.3, endTime: 0.6),
            Timing(word: "second", startTime: 1.2, endTime: 1.5),
            Timing(word: "part", startTime: 1.5, endTime: 1.8),
        ]

        let byDefault = TimedTextSegmenter.segments(
            text: "first part second part", timings: timings, duration: 2)
        let shorter = TimedTextSegmenter.segments(
            text: "first part second part", timings: timings, duration: 2, pauseThreshold: 0.5)

        #expect(texts(byDefault) == ["first part second part"])
        #expect(texts(shorter) == ["first part", "second part"])
    }

    @Test func skipsWordsNotFoundInText() {
        let words = TimedTextSegmenter.align(
            text: "a b c",
            timings: [
                Timing(word: "a", startTime: 0, endTime: 1),
                Timing(word: "x", startTime: 1, endTime: 2),
                Timing(word: "c", startTime: 2, endTime: 3),
            ]
        )

        #expect(words.map { String($0.text.characters) } == ["a b ", "c"])
    }

    @Test func returnsWholeTextWithoutTimings() {
        let results = TimedTextSegmenter.segments(text: " hello ", timings: [], duration: 5)

        #expect(texts(results) == ["hello"])
        #expect(results.first?.startTime == 0)
        #expect(results.first?.endTime == 5)
    }

    @Test func returnsNothingForEmptyText() {
        #expect(TimedTextSegmenter.segments(text: "", timings: [], duration: 1).isEmpty)
    }
}
