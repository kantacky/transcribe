# Transcribe

[![CI](https://github.com/kantacky/transcribe/actions/workflows/ci.yml/badge.svg)](https://github.com/kantacky/transcribe/actions/workflows/ci.yml)
[![Swift](https://img.shields.io/badge/Swift-6.4-F05138?logo=swift&logoColor=white)](https://www.swift.org)
[![Platforms](https://img.shields.io/badge/Platforms-macOS%2026%20%7C%20iOS%2026%20%7C%20visionOS%2026-blue)](#library)

音声ファイルをリアルタイムに文字起こしする macOS 向け CLI と Swift ライブラリです。
文字起こしには既定で Apple の Speech フレームワーク（`SpeechAnalyzer` / `SpeechTranscriber`）を使い、
[FluidAudio](https://github.com/FluidInference/FluidAudio) のローカルモデルに切り替えることもできます。

## Install CLI

```zsh
brew install kantacky/tap/transcribe
```

Homebrew 版は Apple シリコン（arm64）のみ対応しています。

## Usage

```zsh
transcribe meeting.m4a
transcribe meeting.m4a --locale en-US
transcribe meeting.m4a --engine cohere --locale ja-JP
transcribe --version
```

| オプション | 説明 |
| --- | --- |
| `-l`, `--locale <locale>` | 文字起こしに使うロケール（BCP-47、例: `ja-JP`, `en-US`）。省略時はシステムのロケール |
| `-e`, `--engine <engine>` | 認識エンジン（`speech`, `dictation`, `parakeet-ultra`, `parakeet-ja`, `cohere`）。省略時は `speech`。[Engines](#engines) を参照 |
| `-d`, `--diarize [<speakers>]` | 話者分離を行い、発言ごとに話者を付けて出力する。話者数を指定するとその人数に分ける。省略時は自動推定 |
| `--vocabulary <file>` | 認識しやすくする語句のファイル。`dictation` と `parakeet-ultra` で使える。[Vocabulary](#vocabulary) を参照 |
| `--diarizer <model>` | 話者分離のモデル（`vbx`, `sortformer`, `ls-eend`）。省略時は `vbx`。[Speaker diarization](#speaker-diarization) を参照 |
| `--pause-threshold <seconds>` | この秒数以上の無音で発言を区切る。`parakeet-ultra`, `parakeet-ja`, `cohere` で使える。省略時は `1.0` |
| `--clustering-threshold <value>` | 話者をまとめる距離の閾値（0〜2）。`vbx` で使える。省略時は `0.6`。[Speaker diarization](#speaker-diarization) を参照 |
| `--version` | バージョンを表示する |

確定した発言を `[分:秒] テキスト` の形式で標準出力に出力します。
ターミナルに出力しているときは、確定前の途中結果も同じ行に随時表示します。

```text
[0:00] こんにちは。
[0:03] よろしくお願いします。
```

## Engines

`--engine`（`-e`）で認識エンジンを選べます。`speech` と `dictation` 以外は FluidAudio の Core ML モデルを使い、初回はモデルをダウンロードします。
FluidAudio のエンジンは録音全体を処理してから確定した発言をまとめて出力するため、途中結果は表示しません。

| エンジン | モデル | 言語 |
| --- | --- | --- |
| `speech`（既定） | Apple Speech フレームワーク（`SpeechTranscriber`） | `--locale` で指定 |
| `dictation` | Apple Speech フレームワーク（`DictationTranscriber`） | `--locale` で指定。`--vocabulary` が効くが、日本語は `speech` より精度が低い |
| `parakeet-ultra` | Parakeet Ultra | 英語を含む欧州 25 言語（自動判別。`--locale` は使わない） |
| `parakeet-ja` | Parakeet TDT Japanese | 日本語のみ（`--locale` は使わない） |
| `cohere` | Cohere Transcribe 2.0 Nano | 日本語・英語・中国語・韓国語など 14 言語（`--locale` の言語を使う） |

`parakeet-ja` は、複数の文が続く区間で一部の文が抜け落ちることがあります（モデルの既知の制限）。

FluidAudio のエンジンは録音全体を 1 つのテキストとして返すため、文末の句読点か一定以上の無音で発言を区切ります。
無音の長さは `--pause-threshold`（秒、既定 `1.0`）で変えられます。発言が長くつながりすぎるときは小さく、細かく切れすぎるときは大きくします。

```zsh
transcribe meeting.m4a -e cohere --locale ja-JP --pause-threshold 0.6
```

## Vocabulary

`--vocabulary` に固有名詞や専門用語を 1 行に 1 つ書いたファイルを渡すと、その語句を認識しやすくなります。
空行と `#` で始まる行は無視します。

```text
# 社内用語
Kantacky
FluidAudio
```

```zsh
transcribe meeting.m4a -e dictation --locale en-US --vocabulary terms.txt
transcribe meeting.m4a -e parakeet-ultra --vocabulary terms.txt
```

使えるのは `dictation` と `parakeet-ultra` だけです（`speech` は語句を反映せず、`parakeet-ja` と `cohere` はモデルが対応していません）。
語句は認識のヒントとして使われるだけで、必ず出力に反映されるとは限りません。
`dictation` は英語では語句が反映されますが、日本語では反映されないことがあります。
`parakeet-ultra` では 3 文字未満の語句（CJK は 2 文字未満）は無視されます。

## Speaker diarization

`--diarize`（`-d`）で話者分離を行い、発言ごとに話者を付けて出力します。
話者数は自動で推定しますが、人数が分かっているときは `-d 3` のように指定すると精度が上がります。
話者分離には [FluidAudio](https://github.com/FluidInference/FluidAudio) の Core ML モデルを使い、初回はモデルをダウンロードします。
話者分離は録音全体を見て行うため、確定した文字起こしは最後にまとめて出力されます。

`--diarizer` でモデルを選べます。話者数を指定できるのは `vbx` だけです。

| モデル | 最大話者数 | 特徴 |
| --- | --- | --- |
| `vbx`（既定） | 上限なし | pyannote community-1 のオフラインパイプライン。総合的な精度が高く、話者数を指定できる |
| `sortformer` | 4 | NVIDIA Sortformer。雑音や発話の重なりに強く、話者の取り違えが少ない。小さい声は取りこぼしやすい |
| `ls-eend` | 10 | LS-EEND（DIHARD III）。軽量で、発話の重なりに強い。話者がいない区間を誤検出しやすい |

`vbx` では `--clustering-threshold`（0〜2、既定 `0.6`）で話者のまとめ方を調整できます。
大きくすると似た声を同じ話者にまとめて話者数が減り、小さくすると細かく分けて話者数が増えます。
人数が分かっているときは、閾値より話者数の指定を優先してください。

```zsh
transcribe meeting.m4a --diarize --locale ja-JP
transcribe meeting.m4a -d 3
transcribe meeting.m4a -d --diarizer sortformer
transcribe meeting.m4a -d --clustering-threshold 0.8
```

```text
[0:00] Speaker 1: こんにちは。
[0:03] Speaker 2: よろしくお願いします。
```

## Library

Swift Package Manager で `Transcribe` ライブラリとして利用できます（iOS 26 / macOS 26 / visionOS 26 以降）。

```swift
.package(url: "https://github.com/kantacky/transcribe.git", branch: "main"),
```

```swift
.product(name: "Transcribe", package: "transcribe"),
```

ライブラリのモジュール名は `Core` です。

```swift
import Core

let transcriber = Transcriber(locale: Locale(identifier: "ja-JP"))  // engine: .cohere などで切り替え、vocabulary: で語句を渡す
for try await result in try await transcriber.transcribe(audioFileURL: url) {
    if result.kind == .final {
        print(String(result.text.characters))
    }
}

let speakers = try await SpeakerDiarizer(minSpeakers: 2).diarize(audioFileURL: url)  // model: .sortformer などで切り替え
```

## Development

```zsh
swift build
swift test
swift format lint --strict --recursive --configuration .swift-format Package.swift Sources Tests
```

&copy; 2026 Kanta Oikawa
