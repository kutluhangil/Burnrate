// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "UsageKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "UsageCore", targets: ["UsageCore"]),
        .library(name: "UsageUI", targets: ["UsageUI"]),
    ],
    targets: [
        // Snapshot models (docs/API.md) and formatting. No UI.
        .target(name: "UsageCore"),
        // Menu bar sprite, panel and settings.
        .target(name: "UsageUI", dependencies: ["UsageCore"], resources: [.process("Resources")]),
        .testTarget(name: "UsageCoreTests", dependencies: ["UsageCore"]),
        .testTarget(name: "UsageUITests", dependencies: ["UsageUI"]),
    ]
)
