# Transcribe

[![CI](https://github.com/kantacky/transcribe/actions/workflows/ci.yml/badge.svg)](https://github.com/kantacky/transcribe/actions/workflows/ci.yml)

音声ファイルをリアルタイムに文字起こしする macOS 向け CLI と Swift ライブラリです。
文字起こしには Apple の Speech フレームワーク（`SpeechAnalyzer` / `SpeechTranscriber`）を使います。

## Requirements

- macOS 26 (Tahoe) 以降、Apple シリコン（Homebrew 版は arm64 のみ）
- ソースからビルドする場合は Swift 6.4

## Install CLI

```zsh
brew install kantacky/tap/transcribe
```

## Usage

```zsh
transcribe meeting.m4a
transcribe meeting.m4a --locale en-US
transcribe --version
```

| オプション | 説明 |
| --- | --- |
| `-l`, `--locale <locale>` | 文字起こしに使うロケール（BCP-47、例: `ja-JP`, `en-US`）。省略時はシステムのロケール |
| `-d`, `--diarize` | 話者分離を行い、発言ごとに話者を付けて出力する |
| `--min-speakers <n>` | 話者分離で推定する話者数の下限（`--diarize` と併用） |
| `--max-speakers <n>` | 話者分離で推定する話者数の上限（`--diarize` と併用） |
| `--version` | バージョンを表示する |

確定した発言を `[分:秒] テキスト` の形式で標準出力に出力します。
ターミナルに出力しているときは、確定前の途中結果も同じ行に随時表示します。

```text
[0:00] こんにちは。
[0:03] よろしくお願いします。
```

## Speaker diarization

`--diarize`（`-d`）で話者分離を行い、発言ごとに話者を付けて出力します。
話者分離には [FluidAudio](https://github.com/FluidInference/FluidAudio) のオフラインパイプラインを使い、初回はモデルをダウンロードします。
話者分離は録音全体を見て行うため、確定した文字起こしは最後にまとめて出力されます。

```zsh
transcribe meeting.m4a --diarize --locale ja-JP
transcribe meeting.m4a --diarize --min-speakers 2 --max-speakers 3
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

let transcriber = Transcriber(locale: Locale(identifier: "ja-JP"))
for try await result in try await transcriber.transcribe(audioFileURL: url) {
    if result.kind == .final {
        print(String(result.text.characters))
    }
}

let speakers = try await SpeakerDiarizer(minSpeakers: 2).diarize(audioFileURL: url)
```

## Development

```zsh
swift build
swift test
swift format lint --strict --recursive --configuration .swift-format Package.swift Sources Tests
```

&copy; 2026 Kanta Oikawa
