@preconcurrency import CoreML
@preconcurrency import FluidAudio
public import Foundation

/// FluidAudio のモデルで話者分離する。初回はモデルをダウンロードする。
public final actor SpeakerDiarizer {
    private let model: DiarizationModel
    private let minSpeakers: Int?
    private let maxSpeakers: Int?
    private let clusteringThreshold: Double?

    /// - Parameters:
    ///   - model: 話者分離に使うモデル。
    ///   - minSpeakers: 推定する話者数の下限 (`nil` なら自動推定)。`model` が `.vbx` のときだけ効く。
    ///   - maxSpeakers: 推定する話者数の上限 (`nil` なら自動推定)。`model` が `.vbx` のときだけ効く。
    ///   - clusteringThreshold: 話者をまとめる距離の閾値 (0〜2、`nil` なら FluidAudio の既定値)。
    ///     大きいほど似た声を同じ話者にまとめ、話者数が少なくなる。`model` が `.vbx` のときだけ効く。
    public init(
        model: DiarizationModel = .vbx,
        minSpeakers: Int? = nil,
        maxSpeakers: Int? = nil,
        clusteringThreshold: Double? = nil
    ) {
        self.model = model
        self.minSpeakers = minSpeakers
        self.maxSpeakers = maxSpeakers
        self.clusteringThreshold = clusteringThreshold
    }

    /// `clusteringThreshold` に指定できる範囲。
    public static let clusteringThresholdRange: ClosedRange<Double> = 0...2

    public func diarize(audioFileURL: URL) async throws -> [SpeakerSegment] {
        // FluidAudio の debug ログがライブ表示に混ざらないようにする。
        AppLogger.minimumLevel = .warning
        let segments: [(id: String, start: TimeInterval, end: TimeInterval)] =
            switch model {
            case .vbx: try await diarizeWithVBx(audioFileURL: audioFileURL)
            case .sortformer: try await diarizeWithSortformer(audioFileURL: audioFileURL)
            case .lsEEND: try await diarizeWithLSEEND(audioFileURL: audioFileURL)
            }
        return Self.normalize(segments)
    }

    private func diarizeWithVBx(
        audioFileURL: URL
    ) async throws -> [(id: String, start: TimeInterval, end: TimeInterval)] {
        var config = OfflineDiarizerConfig.default
        config.clustering.minSpeakers = minSpeakers
        config.clustering.maxSpeakers = maxSpeakers
        if let clusteringThreshold {
            config.clustering.threshold = clusteringThreshold
        }

        let manager = OfflineDiarizerManager(config: config)
        let modelConfiguration = MLModelConfiguration()
        modelConfiguration.computeUnits = .cpuAndNeuralEngine
        // prewarm でも `[Profiling]` 行が stderr に直接書かれる。
        do {
            let silencer = StandardErrorSilencer()
            defer { silencer.restore() }
            try await manager.prepareModels(configuration: modelConfiguration)
        }

        let samples = try AudioConverter().resampleAudioFile(audioFileURL)

        let result: DiarizationResult
        do {
            // `[Profiling]` 行は AppLogger を経由せず stderr に直接書かれるため、処理中だけ stderr を捨てる。
            let silencer = StandardErrorSilencer()
            defer { silencer.restore() }
            result = try await manager.process(audio: samples)
        } catch OfflineDiarizationError.noSpeechDetected {
            return []
        }

        return result.segments.map {
            (
                id: $0.speakerId,
                start: TimeInterval($0.startTimeSeconds),
                end: TimeInterval($0.endTimeSeconds)
            )
        }
    }

    private func diarizeWithSortformer(
        audioFileURL: URL
    ) async throws -> [(id: String, start: TimeInterval, end: TimeInterval)] {
        let diarizer = OfflineSortformerDiarizer()
        try await diarizer.initializeFromHuggingFace()
        let timeline = try diarizer.processComplete(audioFileURL: audioFileURL)
        return Self.segments(of: timeline)
    }

    private func diarizeWithLSEEND(
        audioFileURL: URL
    ) async throws -> [(id: String, start: TimeInterval, end: TimeInterval)] {
        let diarizer = try await LSEENDDiarizer(variant: .dihard3)
        let timeline = try diarizer.processComplete(audioFileURL: audioFileURL)
        return Self.segments(of: timeline)
    }

    private static func segments(
        of timeline: DiarizerTimeline
    ) -> [(id: String, start: TimeInterval, end: TimeInterval)] {
        timeline.speakers.values.flatMap { speaker in
            speaker.finalizedSegments.map {
                (
                    id: String($0.speakerIndex),
                    start: TimeInterval($0.startTime),
                    end: TimeInterval($0.endTime)
                )
            }
        }
    }

    /// 話者 ID を最初に話した順の番号 (1 始まり) に振り直す。
    static func normalize(
        _ segments: [(id: String, start: TimeInterval, end: TimeInterval)]
    ) -> [SpeakerSegment] {
        let sorted = segments.sorted { $0.start < $1.start }
        var numbers: [String: Int] = [:]
        var result: [SpeakerSegment] = []
        for segment in sorted {
            let number: Int
            if let existing = numbers[segment.id] {
                number = existing
            } else {
                number = numbers.count + 1
                numbers[segment.id] = number
            }
            result.append(
                SpeakerSegment(
                    speakerNumber: number,
                    startTime: segment.start,
                    endTime: segment.end
                )
            )
        }
        return result
    }
}

/// 生成から `restore()` までの間、stderr を /dev/null に向ける。
///
/// 非 Sendable な値をクロージャで捕捉すると `@concurrent` なメソッドへ渡せなくなるため、
/// クロージャではなく生成と `restore()` で区間を示す。
private struct StandardErrorSilencer {
    private let saved: Int32

    init() {
        let saved = dup(STDERR_FILENO)
        let devNull = open("/dev/null", O_WRONLY)
        if saved >= 0, devNull >= 0 {
            dup2(devNull, STDERR_FILENO)
        }
        if devNull >= 0 { close(devNull) }
        if saved >= 0, devNull < 0 {
            close(saved)
            self.saved = -1
        } else {
            self.saved = saved
        }
    }

    func restore() {
        guard saved >= 0 else { return }
        dup2(saved, STDERR_FILENO)
        close(saved)
    }
}
