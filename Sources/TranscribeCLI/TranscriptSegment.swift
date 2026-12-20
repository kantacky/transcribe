import Foundation
import TranscribeCore

struct TranscriptSegment: Identifiable, Equatable {
    init(
        startTime: TimeInterval?,
        endTime: TimeInterval? = nil,
        text: AttributedString,
        isVolatile: Bool,
        words: [TimedWord] = [],
        speakerNumber: Int? = nil
    ) {
        self.startTime = startTime
        self.endTime = endTime
        self.text = text
        self.isVolatile = isVolatile
        self.words = words
        self.speakerNumber = speakerNumber
    }

    let id = UUID()
    let startTime: TimeInterval?
    let endTime: TimeInterval?
    let text: AttributedString
    let isVolatile: Bool
    let words: [TimedWord]
    /// 話者分離で割り当てた話者の番号 (1 始まり)。未割り当てなら `nil`。
    let speakerNumber: Int?
}
