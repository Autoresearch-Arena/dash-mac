// swift-tools-version: 6.2
// Author: Claude Opus 5.6 Low
// Date: 22-December-2026
// PURPOSE: Swift package for the DASH Mac app: DashCore (engine and results reading, testable without a
//          window) and DashMac (the SwiftUI app). scripts/build-app.sh wraps the result into DASH.app.
// SRP/DRY check: Pass - build definition only; no outside packages.
import PackageDescription

let package = Package(
    name: "DashMac",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "DashCore", resources: [.copy("Resources/prelude.js"), .copy("Resources/dash-engine.js")]),
        .executableTarget(name: "DashMac", dependencies: ["DashCore"]),
        .testTarget(name: "DashCoreTests", dependencies: ["DashCore"], resources: [.copy("Resources/golden.json")]),
    ]
)
