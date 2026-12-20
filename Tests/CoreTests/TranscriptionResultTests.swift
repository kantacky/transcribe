import Foundation
import Testing

@testable import Core

@Suite struct TranscriptionResultTests {
    @Test func defaultsEndTimeAndWords() {
        let result = TranscriptionResult(text: "hello", kind: .volatile, startTime: 1)

        #expect(result.text == "hello")
        #expect(result.kind == .volatile)
        #expect(result.startTime == 1)
        #expect(result.endTime == nil)
        #expect(result.words.isEmpty)
    }

    @Test func keepsGivenWords() {
        let words = [
            TimedWord(text: "hello", startTime: 0, endTime: 0.5),
            TimedWord(text: " world", startTime: 0.5, endTime: 1),
        ]

        let result = TranscriptionResult(
            text: "hello world", kind: .final, startTime: 0, endTime: 1, words: words)

        #expect(result.kind == .final)
        #expect(result.endTime == 1)
        #expect(result.words == words)
    }
}
