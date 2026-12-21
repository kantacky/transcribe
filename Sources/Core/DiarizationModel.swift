/// 話者分離に使うモデル。いずれも FluidAudio の Core ML モデルで、初回はダウンロードする。
public enum DiarizationModel: String, CaseIterable, Sendable {
    /// pyannote community-1 のオフラインパイプライン (セグメンテーション + WeSpeaker 埋め込み + VBx クラスタリング)。
    /// 話者数の上限はなく、話者数を指定できる。
    case vbx

    /// NVIDIA Sortformer (オフライン版)。雑音や発話の重なりに強く、話者の取り違えが少ない。
    /// 最大 4 話者で、小さい声は取りこぼしやすい。
    case sortformer

    /// LS-EEND (DIHARD III で学習したもの)。軽量で、発話の重なりに強い。最大 10 話者。
    case lsEEND = "ls-eend"

    /// 話者数 (`minSpeakers` / `maxSpeakers`) を指定できるか。
    public var supportsSpeakerCount: Bool {
        self == .vbx
    }

    /// 話者をまとめる閾値 (`clusteringThreshold`) を指定できるか。
    public var supportsClusteringThreshold: Bool {
        self == .vbx
    }
}
