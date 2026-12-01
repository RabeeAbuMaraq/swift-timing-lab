// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LyricsCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "LyricsCore", targets: ["LyricsCore"]),
        .executable(name: "timing-lab", targets: ["TimingLab"])
    ],
    targets: [
        .target(name: "LyricsCore"),
        .executableTarget(name: "TimingLab", dependencies: ["LyricsCore"]),
        .testTarget(name: "LyricsCoreTests", dependencies: ["LyricsCore"])
    ]
)
