// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MacMonitor",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "MacMonitor", targets: ["MacMonitor"]),
    ],
    targets: [
        // Read-only Mac readings: CPU, memory, disks, network, processes, GPU, SMC sensors, power,
        // SMART and a health score. IOKit, AppleSMC, the HID event system and IOReport; no root.
        .target(name: "MacMonitor", linkerSettings: [.linkedFramework("IOKit")]),
        .testTarget(name: "MacMonitorTests", dependencies: ["MacMonitor"], resources: [.copy("Fixtures")]),
    ]
)
