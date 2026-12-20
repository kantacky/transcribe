// swift-tools-version: 6.4

import PackageDescription

let swiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("ImmutableWeakCaptures"),
]

let package = Package(
    name: "Transcribe",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "TranscribeCore", targets: ["TranscribeCore"]),
        .executable(name: "TranscribeCLI", targets: ["TranscribeCLI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.2"),
        .package(url: "https://github.com/FluidInference/FluidAudio.git", from: "0.18.7"),
    ],
    targets: [
        .target(
            name: "TranscribeDomain",
            swiftSettings: swiftSettings
        ),
        .target(
            name: "TranscribeExport",
            dependencies: [
                "TranscribeDomain"
            ],
            swiftSettings: swiftSettings
        ),
        .target(
            name: "TranscribeCore",
            dependencies: [
                "TranscribeDomain",
                .product(name: "FluidAudio", package: "FluidAudio"),
            ],
            swiftSettings: swiftSettings
        ),
        .executableTarget(
            name: "TranscribeCLI",
            dependencies: [
                "TranscribeCore",
                "TranscribeDomain",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
