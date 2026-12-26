// swift-tools-version: 6.2
// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: Swift package for Swan Singer: SwanCore (engine and results reading, testable without a
//          window) and SwanSinger (the SwiftUI app). scripts/build-app.sh wraps the result into Swan Singer.app.
// SRP/DRY check: Pass - build definition only; no outside packages.
import PackageDescription

let package = Package(
    name: "SwanSinger",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "SwanCore", resources: [.copy("Resources/prelude.js"), .copy("Resources/dash-engine.js"), .copy("Resources/arena-page.js"),
                                                .copy("Resources/token-families.json")]),
        .executableTarget(name: "SwanSinger", dependencies: ["SwanCore"]),
        .testTarget(name: "SwanCoreTests", dependencies: ["SwanCore"], resources: [.copy("Resources/golden.json")]),
        .testTarget(name: "SwanSingerTests", dependencies: ["SwanSinger", "SwanCore"]),
    ]
)
