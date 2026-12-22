import ArgumentParser
import Core
import Darwin
import Foundation

@main
struct TranscribeCLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "transcribe",
        abstract: "指定した音声ファイルをリアルタイムに文字起こしして標準出力に出力します。",
        version: transcribeVersion
    )

    @Argument(help: "文字起こしする音声ファイルのパス")
    var audioFilePath: String

    @Option(name: [.short, .customLong("locale")], help: "文字起こしに使用するロケール (BCP-47)。例: ja-JP, en-US")
    var localeIdentifier: String?

    @Option(
        name: [.short, .long],
        help: ArgumentHelp(
            "文字起こしに使う認識エンジン。speech と dictation 以外は初回にモデルをダウンロードし、録音全体を処理してから結果を出力します。",
            valueName: "engine"
        )
    )
    var engine: TranscriptionEngine = .speech

    @Option(
        name: [.short, .long],
        defaultAsFlag: .auto,
        help: ArgumentHelp(
            "話者分離を行い、発言ごとに話者を付けて出力します。話者数を指定するとその人数に分けます。初回はモデルをダウンロードします。",
            valueName: "speakers"
        )
    )
    var diarize: SpeakerCount?

    @Option(
        name: .long,
        help: ArgumentHelp(
            "話者分離に使うモデル (vbx, sortformer, ls-eend)。省略時は vbx。話者数を指定できるのは vbx だけです。",
            valueName: "model"
        )
    )
    var diarizer: DiarizationModel?

    @Option(
        name: .long,
        help: ArgumentHelp(
            "認識しやすくする語句を 1 行に 1 つ書いたファイル。空行と # で始まる行は無視します。dictation と parakeet-ultra で使えます。",
            valueName: "file"
        )
    )
    var vocabulary: String?

    @Option(
        name: .long,
        help: ArgumentHelp(
            "この秒数以上の無音で発言を区切ります。録音全体を処理するエンジン (parakeet-ultra, parakeet-ja, cohere) で使えます。省略時は 1.0。",
            valueName: "seconds"
        )
    )
    var pauseThreshold: Double?

    @Option(
        name: .long,
        help: ArgumentHelp(
            "話者をまとめる距離の閾値 (0〜2)。大きいほど似た声を同じ話者にまとめ、話者数が少なくなります。--diarizer vbx で使えます。省略時は 0.6。",
            valueName: "value"
        )
    )
    var clusteringThreshold: Double?

    mutating func validate() throws {
        if vocabulary != nil, !engine.supportsVocabulary {
            throw ValidationError(
                "--vocabulary は --engine \(engine.rawValue) では使えません (dictation, parakeet-ultra で使えます)"
            )
        }
        if let pauseThreshold {
            guard engine.isBatch else {
                throw ValidationError(
                    "--pause-threshold は --engine \(engine.rawValue) では使えません (parakeet-ultra, parakeet-ja, cohere で使えます)"
                )
            }
            guard pauseThreshold > 0 else {
                throw ValidationError("--pause-threshold は 0 より大きい値を指定してください")
            }
        }
        if let clusteringThreshold {
            guard diarize != nil else {
                throw ValidationError("--clustering-threshold は --diarize と一緒に指定してください")
            }
            let model = diarizer ?? .vbx
            guard model.supportsClusteringThreshold else {
                throw ValidationError(
                    "--diarizer \(model.rawValue) では --clustering-threshold を使えません")
            }
            guard SpeakerDiarizer.clusteringThresholdRange.contains(clusteringThreshold) else {
                throw ValidationError("--clustering-threshold は 0 以上 2 以下を指定してください")
            }
        }
        if case .exactly(let count) = diarize, count < 1 {
            throw ValidationError("--diarize の話者数は 1 以上を指定してください")
        }
        if let diarizer {
            guard diarize != nil else {
                throw ValidationError("--diarizer は --diarize と一緒に指定してください")
            }
            if case .exactly = diarize, !diarizer.supportsSpeakerCount {
                throw ValidationError("--diarizer \(diarizer.rawValue) では話者数を指定できません")
            }
        }
    }

    mutating func run() async throws {
        let url = URL(fileURLWithPath: (audioFilePath as NSString).expandingTildeInPath)

        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ValidationError("ファイルが見つかりません: \(url.path)")
        }

        let locale = localeIdentifier.map { Locale(identifier: $0) } ?? .current
        let terms = try vocabulary.map(Self.readVocabulary) ?? []
        let transcriber = Transcriber(
            locale: locale,
            engine: engine,
            vocabulary: terms,
            pauseThreshold: pauseThreshold ?? Transcriber.defaultPauseThreshold
        )
        if engine.isBatch {
            Self.printToStandardError("文字起こししています...")
        }
        let stream = try await transcriber.transcribe(audioFileURL: url)

        let diarization: Task<[SpeakerSegment], Error>?
        if let diarize {
            let speakers: Int? =
                switch diarize {
                case .auto: nil
                case .exactly(let count): count
                }
            let diarizer = SpeakerDiarizer(
                model: diarizer ?? .vbx,
                minSpeakers: speakers,
                maxSpeakers: speakers,
                clusteringThreshold: clusteringThreshold
            )
            diarization = Task {
                try await diarizer.diarize(audioFileURL: url)
            }
        } else {
            diarization = nil
        }

        let isTTY = isatty(fileno(stdout)) != 0
        var lastVolatileRows = 0
        var finalSegments: [TranscriptSegment] = []

        for try await result in stream {
            let text = String(result.text.characters)
            let line = "[\(Self.formatTimestamp(result.startTime))] \(text)"

            if diarization != nil, result.kind == .final {
                // 話者分離が終わるまで確定結果を溜めておき、最後に話者を付けて出力する
                finalSegments.append(
                    TranscriptSegment(
                        startTime: result.startTime,
                        endTime: result.endTime,
                        text: result.text,
                        isVolatile: false,
                        words: result.words
                    )
                )
                if isTTY {
                    Self.clearVolatile(rows: lastVolatileRows)
                    lastVolatileRows = 0
                }
                continue
            }

            switch result.kind {
            case .volatile:
                if isTTY {
                    Self.clearVolatile(rows: lastVolatileRows)
                    print(line, terminator: "")
                    fflush(stdout)
                    lastVolatileRows = Self.rowsOccupied(by: line)
                }
            case .final:
                if isTTY {
                    Self.clearVolatile(rows: lastVolatileRows)
                    print(line)
                } else {
                    print(line)
                }
                lastVolatileRows = 0
            }
        }

        if let diarization {
            if isTTY {
                Self.clearVolatile(rows: lastVolatileRows)
                lastVolatileRows = 0
            }
            Self.printToStandardError("話者分離しています...")
            let speakers = try await diarization.value
            for segment in SpeakerAttribution.attribute(finalSegments, speakers: speakers) {
                print(Self.line(for: segment))
            }
            return
        }

        if isTTY && lastVolatileRows > 0 {
            print("")
        }
    }

    /// 1 行に 1 語句のファイルを読む。前後の空白を除き、空行と # で始まる行は飛ばす。
    private static func readVocabulary(path: String) throws -> [String] {
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ValidationError("語彙ファイルが見つかりません: \(url.path)")
        }
        return try String(contentsOf: url, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }

    private static func line(for segment: TranscriptSegment) -> String {
        let text = String(segment.text.characters)
        let timestamp = "[\(formatTimestamp(segment.startTime))]"
        guard let speakerNumber = segment.speakerNumber else {
            return "\(timestamp) \(text)"
        }
        return "\(timestamp) Speaker \(speakerNumber): \(text)"
    }

    private static func printToStandardError(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }

    private static func terminalColumns() -> Int {
        var ws = winsize()
        if ioctl(fileno(stdout), TIOCGWINSZ, &ws) == 0, ws.ws_col > 0 {
            return Int(ws.ws_col)
        }
        return 80
    }

    private static func displayWidth(of string: String) -> Int {
        var width = 0
        for scalar in string.unicodeScalars {
            let value = scalar.value
            if value == 0 { continue }
            // East Asian Wide / Fullwidth ranges (approximation)
            if (0x1100...0x115F).contains(value)
                || (0x2E80...0x303E).contains(value)
                || (0x3041...0x33FF).contains(value)
                || (0x3400...0x4DBF).contains(value)
                || (0x4E00...0x9FFF).contains(value)
                || (0xA000...0xA4CF).contains(value)
                || (0xAC00...0xD7A3).contains(value)
                || (0xF900...0xFAFF).contains(value)
                || (0xFE30...0xFE4F).contains(value)
                || (0xFF00...0xFF60).contains(value)
                || (0xFFE0...0xFFE6).contains(value)
                || (0x20000...0x2FFFD).contains(value)
                || (0x30000...0x3FFFD).contains(value)
            {
                width += 2
            } else {
                width += 1
            }
        }
        return width
    }

    private static func rowsOccupied(by line: String) -> Int {
        let cols = terminalColumns()
        let width = displayWidth(of: line)
        if width == 0 { return 1 }
        return (width + cols - 1) / cols
    }

    private static func clearVolatile(rows: Int) {
        guard rows > 0 else { return }
        // Move cursor to start of current line
        print("\r", terminator: "")
        // Move up to the first row of the previous render
        if rows > 1 {
            print("\u{1B}[\(rows - 1)A", terminator: "")
        }
        // Erase from cursor to end of screen
        print("\u{1B}[0J", terminator: "")
    }

    private static func formatTimestamp(_ time: TimeInterval?) -> String {
        guard
            let time,
            time.isFinite,
            time < TimeInterval(Int.max)
        else {
            return "--:--"
        }

        let totalSeconds = max(0, Int(time.rounded(.down)))
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60

        return "\(minutes):\(seconds.formatted(.number.precision(.integerLength(2))))"
    }
}
