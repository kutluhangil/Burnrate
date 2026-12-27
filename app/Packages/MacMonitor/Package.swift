// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MacMonitor",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "MacMonitor", targets: ["MacMonitor"]),
        .library(name: "MacVitals", targets: ["MacVitals"]),
    ],
    targets: [
        // CPU load, memory and Keep Awake through public APIs only: all of the Mac that the
        // sandboxed App Store edition (Burnrate Lite) may link.
        .target(name: "MacVitals", linkerSettings: [.linkedFramework("IOKit")]),
        // The full app's read-only readings on top: disks, network, processes, GPU, SMC sensors, power,
        // SMART and a health score. AppleSMC, the HID event system and IOReport; no root.
        .target(name: "MacMonitor", dependencies: ["MacVitals"], linkerSettings: [.linkedFramework("IOKit")]),
        .testTarget(name: "MacMonitorTests", dependencies: ["MacMonitor", "MacVitals"], resources: [.copy("Fixtures")]),
    ]
)
