// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "TerminalReplay",
    platforms: [
        .macOS(.v15),
        .iOS(.v17),
    ],
    products: [
        .library(
            name: "TerminalReplayCore",
            targets: ["TerminalReplayCore"]
        ),
        .library(
            name: "TmuxReplayKit",
            targets: ["TmuxReplayKit"]
        ),
    ],
    targets: [
        .target(
            name: "TerminalReplayCore"
        ),
        .target(
            name: "TmuxReplayKit",
            dependencies: ["TerminalReplayCore"]
        ),
        .testTarget(
            name: "TerminalReplayCoreTests",
            dependencies: ["TerminalReplayCore"]
        ),
        .testTarget(
            name: "TmuxReplayKitTests",
            dependencies: ["TmuxReplayKit"]
        ),
    ]
)
