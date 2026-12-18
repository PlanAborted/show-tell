// swift-tools-version: 6.2
// show-tell: records the screen and the mic under a small pill, and on Escape hands back a timed
// transcript and the frames worth a look. Run it from a terminal, or spawn it from another app.
import PackageDescription

let package = Package(
    name: "show-tell",
    // SpeechAnalyzer and SpeechTranscriber, the on-device transcript with word times, need macOS 26.
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "ShowTellCore"),
        // AppKit, Carbon and ScreenCaptureKit call back on their own queues: Swift 5 mode keeps
        // those callbacks free of Swift 6's isolation checks, which their headers do not annotate.
        .executableTarget(
            name: "show-tell",
            dependencies: ["ShowTellCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "ShowTellCoreTests", dependencies: ["ShowTellCore"]),
    ]
)
