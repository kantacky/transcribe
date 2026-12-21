/// 文字起こしに使う認識エンジン。
public enum TranscriptionEngine: String, CaseIterable, Sendable {
    /// Apple の Speech フレームワーク (`SpeechAnalyzer` / `SpeechTranscriber`)。
    /// 途中結果を随時返す。
    case speech

    /// Apple の Speech フレームワークの `DictationTranscriber`。途中結果を随時返す。
    /// `vocabulary` の語句を認識に反映できる (英語で効果を確認済み。日本語では効かず、精度も `speech` より低い)。
    case dictation

    /// FluidAudio の Parakeet Ultra。英語を含む欧州 25 言語。言語は自動判別する。
    case parakeetUltra = "parakeet-ultra"

    /// FluidAudio の Parakeet TDT Japanese。日本語専用。
    case parakeetJapanese = "parakeet-ja"

    /// FluidAudio の Cohere Transcribe 2.0 Nano。日本語・英語・中国語・韓国語など 14 言語。
    case cohere

    /// 録音全体を処理してから結果を返すか (途中結果を返さないか)。
    public var isBatch: Bool {
        switch self {
        case .speech, .dictation: false
        case .parakeetUltra, .parakeetJapanese, .cohere: true
        }
    }

    /// 認識しやすくする語句 (`Transcriber` の `vocabulary`) を使えるか。
    public var supportsVocabulary: Bool {
        switch self {
        case .dictation, .parakeetUltra: true
        case .speech, .parakeetJapanese, .cohere: false
        }
    }
}
