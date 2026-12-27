// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "UsageKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "UsageCore", targets: ["UsageCore"]),
        .library(name: "UsageTools", targets: ["UsageTools"]),
        .library(name: "UsageUI", targets: ["UsageUI"]),
        .library(name: "LiteUI", targets: ["LiteUI"]),
    ],
    dependencies: [
        .package(path: "../MacMonitor"),
    ],
    targets: [
        // Snapshot models (docs/API.md), the core's process and formatting. No UI.
        .target(name: "UsageCore"),
        // The dot font both apps draw their numerals with.
        .target(name: "DotKit"),
        // What only the full app does: Docker, the Claude Code status line hook, the update check.
        // Burnrate Lite must never link it.
        .target(name: "UsageTools", dependencies: ["UsageCore"]),
        // Menu bar sprite, panel and settings of the full app.
        .target(name: "UsageUI", dependencies: ["UsageCore", "UsageTools", "DotKit", .product(name: "MacMonitor", package: "MacMonitor")],
                resources: [.process("Resources")]),
        // The dot-matrix panel of Burnrate Lite, the sandboxed App Store edition.
        .target(name: "LiteUI", dependencies: ["UsageCore", "DotKit", .product(name: "MacVitals", package: "MacMonitor")],
                resources: [.process("Resources")]),
        .testTarget(name: "UsageCoreTests", dependencies: ["UsageCore"]),
        .testTarget(name: "UsageToolsTests", dependencies: ["UsageTools", "UsageCore"]),
        .testTarget(name: "UsageUITests", dependencies: ["UsageUI"]),
        .testTarget(name: "LiteUITests", dependencies: ["LiteUI"]),
    ]
)
