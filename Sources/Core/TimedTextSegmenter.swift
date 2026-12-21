import Foundation

/// 録音全体の認識テキストと単語 (トークン) ごとの時刻から、発言単位の結果を作る。
///
/// FluidAudio のモデルは録音全体を 1 つのテキストとして返すため、文末の句読点か
/// 長い無音で区切って `TranscriptionResult` に分ける。
enum TimedTextSegmenter {
    struct Timing: Equatable {
        var word: String
        var startTime: TimeInterval
        var endTime: TimeInterval
    }

    /// 発言を区切る無音の長さの既定値 (秒)。
    static let defaultPauseThreshold: TimeInterval = 1.0

    private static let sentenceTerminators: Set<Character> = [
        "。", "．", "！", "？", ".", "!", "?",
    ]

    /// - Parameter pauseThreshold: この秒数以上の無音があれば発言を区切る。
    static func segments(
        text: String,
        timings: [Timing],
        duration: TimeInterval?,
        pauseThreshold: TimeInterval = defaultPauseThreshold
    ) -> [TranscriptionResult] {
        let words = align(text: text, timings: timings)

        guard !words.isEmpty else {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return []
            }
            return [
                TranscriptionResult(
                    text: AttributedString(trimmed),
                    kind: .final,
                    startTime: 0,
                    endTime: duration
                )
            ]
        }

        var groups: [[TimedWord]] = []
        var current: [TimedWord] = []
        for word in words {
            if let last = current.last, word.startTime - last.endTime >= pauseThreshold {
                groups.append(current)
                current = []
            }
            current.append(word)
            if endsSentence(word) {
                groups.append(current)
                current = []
            }
        }
        if !current.isEmpty {
            groups.append(current)
        }

        return groups.compactMap { group in
            var text = AttributedString()
            for word in group {
                text.append(word.text)
            }
            let trimmed = String(text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let first = group.first, let last = group.last else {
                return nil
            }
            return TranscriptionResult(
                text: AttributedString(trimmed),
                kind: .final,
                startTime: first.startTime,
                endTime: last.endTime,
                words: group
            )
        }
    }

    /// 各時刻の単語を `text` 上で順に探し、`text` を漏れなく単語ごとに切り分ける。
    ///
    /// 単語の間にある空白や句読点 (時刻が付かないことがある) は直前の単語に含める。
    /// `text` 上に見つからない単語は捨てる (その部分の文字は前後の単語に含まれる)。
    static func align(text: String, timings: [Timing]) -> [TimedWord] {
        var anchors: [(start: String.Index, timing: Timing)] = []
        var cursor = text.startIndex
        for timing in timings {
            let needle = normalize(timing.word)
            guard !needle.isEmpty,
                let range = text.range(of: needle, range: cursor..<text.endIndex)
            else {
                continue
            }
            anchors.append((range.lowerBound, timing))
            cursor = range.upperBound
        }

        return anchors.indices.map { index in
            let lower = index == anchors.startIndex ? text.startIndex : anchors[index].start
            let upper = index + 1 < anchors.endIndex ? anchors[index + 1].start : text.endIndex
            let timing = anchors[index].timing
            return TimedWord(
                text: AttributedString(String(text[lower..<upper])),
                startTime: timing.startTime,
                endTime: timing.endTime
            )
        }
    }

    private static func normalize(_ word: String) -> String {
        word.replacingOccurrences(of: "\u{2581}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func endsSentence(_ word: TimedWord) -> Bool {
        let trimmed = String(word.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = trimmed.last else {
            return false
        }
        return sentenceTerminators.contains(last)
    }
}
