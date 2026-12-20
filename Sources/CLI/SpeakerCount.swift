import ArgumentParser

/// `--diarize` に渡す話者数。値を省略したときは自動推定する。
enum SpeakerCount: Equatable, ExpressibleByArgument, CustomStringConvertible {
    case auto
    case exactly(Int)

    init?(argument: String) {
        if argument == "auto" {
            self = .auto
        } else if let count = Int(argument) {
            // 1 未満は validate() でエラーにする
            self = .exactly(count)
        } else {
            return nil
        }
    }

    var description: String {
        switch self {
        case .auto: "auto"
        case .exactly(let count): String(count)
        }
    }
}
