@preconcurrency import CoreML
@preconcurrency import FluidAudio
import Foundation

/// FluidAudio のモデルで録音全体を文字起こしする。初回はモデルをダウンロードする。
enum FluidAudioTranscriber {
    /// 16 kHz モノラルの音声を文字起こしし、発言ごとの確定結果を返す。
    static func transcribe(
        samples: [Float],
        engine: TranscriptionEngine,
        locale: Locale,
        vocabulary: [String],
        pauseThreshold: TimeInterval
    ) async throws -> [TranscriptionResult] {
        // FluidAudio の debug ログが出力に混ざらないようにする。
        AppLogger.minimumLevel = .warning

        let duration = TimeInterval(samples.count) / TimeInterval(CohereAsrConfig.sampleRate)

        switch engine {
        case .speech, .dictation:
            preconditionFailure("Speech フレームワークは FluidAudio では扱わない")
        case .parakeetUltra:
            return try await transcribeWithParakeet(
                samples: samples, version: .ultra, vocabulary: vocabulary, duration: duration,
                pauseThreshold: pauseThreshold)
        case .parakeetJapanese:
            return try await transcribeWithParakeet(
                samples: samples, version: .tdtJa, vocabulary: [], duration: duration,
                pauseThreshold: pauseThreshold)
        case .cohere:
            return try await transcribeWithCohere(
                samples: samples, locale: locale, duration: duration,
                pauseThreshold: pauseThreshold)
        }
    }

    private static func transcribeWithParakeet(
        samples: [Float],
        version: AsrModelVersion,
        vocabulary: [String],
        duration: TimeInterval,
        pauseThreshold: TimeInterval
    ) async throws -> [TranscriptionResult] {
        let models = try await AsrModels.downloadAndLoad(version: version)
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        if !vocabulary.isEmpty {
            await manager.setCustomVocabulary(vocabulary.map { CustomVocabularyTerm(text: $0) })
        }

        var decoderState = TdtDecoderState.make(decoderLayers: version.decoderLayers)
        let result = try await manager.transcribe(samples, decoderState: &decoderState)

        let timings = (result.tokenTimings ?? []).map {
            TimedTextSegmenter.Timing(word: $0.token, startTime: $0.startTime, endTime: $0.endTime)
        }
        return TimedTextSegmenter.segments(
            text: result.text, timings: timings, duration: duration, pauseThreshold: pauseThreshold)
    }

    private static func transcribeWithCohere(
        samples: [Float],
        locale: Locale,
        duration: TimeInterval,
        pauseThreshold: TimeInterval
    ) async throws -> [TranscriptionResult] {
        guard
            let code = locale.language.languageCode?.identifier,
            let language = CohereAsrConfig.Language(rawValue: code)
        else {
            throw TranscriptionError.localeNotSupported
        }

        let model = CohereAsrConfig.Model.transcribe2Nano
        let modelDirectory = try await cohereModelDirectory(for: model)
        let models = try await CoherePipeline.loadModels(
            encoderDir: modelDirectory,
            decoderDir: modelDirectory,
            vocabDir: modelDirectory,
            model: model
        )

        let result = try await CoherePipeline().transcribeLong(
            audio: samples,
            models: models,
            language: language
        )

        let timings = (result.wordTimings ?? []).map {
            TimedTextSegmenter.Timing(word: $0.word, startTime: $0.startTime, endTime: $0.endTime)
        }
        return TimedTextSegmenter.segments(
            text: result.text, timings: timings, duration: duration, pauseThreshold: pauseThreshold)
    }

    /// Cohere のモデルを FluidAudio の既定のキャッシュ (Application Support/FluidAudio/Models) に用意する。
    private static func cohereModelDirectory(for model: CohereAsrConfig.Model) async throws -> URL {
        let applicationSupport = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let modelsDirectory = applicationSupport.appendingPathComponent("FluidAudio/Models")
        let target = modelsDirectory.appendingPathComponent(model.repo.folderName)

        let isComplete = ModelNames.CohereTranscribe.requiredModels.allSatisfy {
            FileManager.default.fileExists(atPath: target.appendingPathComponent($0).path)
        }
        if !isComplete {
            try await ModelHub.download(model.repo, to: modelsDirectory)
        }
        return target
    }
}
