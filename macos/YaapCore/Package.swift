// swift-tools-version: 6.0
// YaapCore: the Yaap app's protocol code, Foundation only, so `swift test`
// runs from the command line. It follows bridge/src/protocol.rs and
// bridge/src/cards.rs exactly; protocol/vectors/ checks that it does.

import PackageDescription

let package = Package(
    name: "YaapCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "YaapCore", targets: ["YaapCore"]),
    ],
    targets: [
        .target(name: "YaapCore"),
        .testTarget(name: "YaapCoreTests", dependencies: ["YaapCore"]),
    ]
)
