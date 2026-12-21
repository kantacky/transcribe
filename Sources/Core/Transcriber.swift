public import AVFoundation
@preconcurrency import FluidAudio
import Speech

public final actor Transcriber {
    private let locale: Locale
    private let engine: TranscriptionEngine
    private let pauseThreshold: TimeInterval
    private let converter = BufferConverter()

    private var transcriber: SpeechTranscriber?
    private var analyzer: SpeechAnalyzer?

    /// - Parameters:
    ///   - locale: 文字起こしする言語。`parakeetUltra` は言語を自動判別し、`parakeetJapanese` は日本語専用のため使わない。
    ///   - engine: 認識エンジン。`speech` 以外は録音全体を処理してから確定結果だけを返す。
    ///   - pauseThreshold: この秒数以上の無音があれば発言を区切る。
    ///     録音全体を 1 つのテキストとして返すエンジン (`engine.isBatch` が `true`) だけで使う。
    public init(
        locale: Locale = .current,
        engine: TranscriptionEngine = .speech,
        pauseThreshold: TimeInterval = Transcriber.defaultPauseThreshold
    ) {
        self.locale = locale
        self.engine = engine
        self.pauseThreshold = pauseThreshold
    }

    /// `pauseThreshold` の既定値 (秒)。
    public static let defaultPauseThreshold: TimeInterval = TimedTextSegmenter.defaultPauseThreshold

    public static var supportedLocales: [Locale] {
        get async {
            await SpeechTranscriber.supportedLocales
        }
    }

    public func transcribe(
        audioFileURL: URL
    ) async throws -> AsyncThrowingStream<TranscriptionResult, any Error> {
        if engine.isBatch {
            let samples = try AudioConverter().resampleAudioFile(audioFileURL)
            return batchResults(samples: { samples })
        }
        let audioBuffers = try audioBuffers(from: audioFileURL)
        return try await transcribe(audioBuffers: audioBuffers)
    }

    public func transcribe(
        audioBuffers: AsyncThrowingStream<AVAudioPCMBuffer, any Error>
    ) async throws -> AsyncThrowingStream<TranscriptionResult, any Error> {
        if engine.isBatch {
            return batchResults(samples: {
                let converter = AudioConverter()
                var samples: [Float] = []
                for try await buffer in audioBuffers {
                    samples.append(contentsOf: try converter.resampleBuffer(buffer))
                }
                return samples
            })
        }

        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: [.audioTimeRange]
        )

        self.transcriber = transcriber
        self.analyzer = SpeechAnalyzer(modules: [transcriber])

        try await ensureModel(for: transcriber, locale: locale)

        guard let analyzer else {
            throw TranscriptionError.failedToSetupRecognitionStream
        }

        guard
            let analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(
                compatibleWith: [transcriber]
            )
        else {
            throw TranscriptionError.failedToSetupRecognitionStream
        }

        let (inputStream, inputContinuation) = AsyncStream.makeStream(
            of: AnalyzerInput.self
        )

        let (resultStream, resultContinuation) = AsyncThrowingStream.makeStream(
            of: TranscriptionResult.self
        )

        Task {
            do {
                try await analyzer.start(inputSequence: inputStream)
            } catch {
                resultContinuation.finish(throwing: error)
            }
        }

        Task {
            do {
                for try await buffer in audioBuffers {
                    let convertedBuffer = try converter.convertBuffer(buffer, to: analyzerFormat)
                    inputContinuation.yield(AnalyzerInput(buffer: convertedBuffer))
                }

                inputContinuation.finish()
                try await analyzer.finalizeAndFinishThroughEndOfInput()
            } catch {
                resultContinuation.finish(throwing: error)
            }
        }

        Task {
            do {
                for try await result in transcriber.results {
                    let kind: TranscriptionResult.Kind = result.isFinal ? .final : .volatile

                    let words = result.text.runs.compactMap { run -> TimedWord? in
                        guard let range = run.audioTimeRange else {
                            return nil
                        }
                        return TimedWord(
                            text: AttributedString(result.text[run.range]),
                            startTime: range.start.seconds,
                            endTime: range.end.seconds
                        )
                    }

                    resultContinuation.yield(
                        TranscriptionResult(
                            text: result.text,
                            kind: kind,
                            startTime: result.range.start.seconds,
                            endTime: result.range.end.seconds,
                            words: words
                        )
                    )
                }

                resultContinuation.finish()
            } catch {
                resultContinuation.finish(throwing: error)
            }
        }

        resultContinuation.onTermination = { _ in
            inputContinuation.finish()
        }

        return resultStream
    }

    /// FluidAudio のエンジンで録音全体を処理し、確定結果だけを流す。
    private func batchResults(
        samples: sending @escaping () async throws -> [Float]
    ) -> AsyncThrowingStream<TranscriptionResult, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: TranscriptionResult.self)
        let task = Task {
            do {
                let results = try await FluidAudioTranscriber.transcribe(
                    samples: try await samples(),
                    engine: engine,
                    locale: locale,
                    pauseThreshold: pauseThreshold
                )
                for result in results {
                    continuation.yield(result)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }

        continuation.onTermination = { _ in
            task.cancel()
        }

        return stream
    }

    private func audioBuffers(
        from url: URL,
        frameCapacity: AVAudioFrameCount = 4_096
    ) throws -> AsyncThrowingStream<AVAudioPCMBuffer, any Error> {
        let audioFile = try AVAudioFile(forReading: url)

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    while !Task.isCancelled {
                        let framesRemaining = audioFile.length - audioFile.framePosition

                        guard framesRemaining > 0 else {
                            break
                        }

                        let nextFrameCapacity = min(
                            frameCapacity, AVAudioFrameCount(framesRemaining))
                        guard
                            let buffer = AVAudioPCMBuffer(
                                pcmFormat: audioFile.processingFormat,
                                frameCapacity: nextFrameCapacity
                            )
                        else {
                            break
                        }

                        try audioFile.read(into: buffer)

                        guard buffer.frameLength > 0 else {
                            break
                        }

                        continuation.yield(buffer)
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private func ensureModel(
        for transcriber: SpeechTranscriber,
        locale: Locale
    ) async throws {
        let supportedLocales = await SpeechTranscriber.supportedLocales
        let isSupported =
            supportedLocales
            .map { $0.identifier(.bcp47) }
            .contains(locale.identifier(.bcp47))

        guard isSupported else {
            throw TranscriptionError.localeNotSupported
        }

        let installedLocales = await Set(SpeechTranscriber.installedLocales)
        let isInstalled =
            installedLocales
            .map { $0.identifier(.bcp47) }
            .contains(locale.identifier(.bcp47))

        guard !isInstalled else {
            return
        }

        if let downloader = try await AssetInventory.assetInstallationRequest(
            supporting: [transcriber]
        ) {
            try await downloader.downloadAndInstall()
        }
    }
}
