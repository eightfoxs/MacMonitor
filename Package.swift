// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "MacMonitor",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MacMonitor", targets: ["MacMonitor"]),
        .executable(name: "FanHelper", targets: ["FanHelper"]),
    ],
    targets: [
        .target(
            name: "MacMonitorShared",
            path: "Sources/Shared"
        ),
        .executableTarget(
            name: "MacMonitor",
            dependencies: ["MacMonitorShared"],
            path: "Sources/MacMonitor"
        ),
        .executableTarget(
            name: "FanHelper",
            dependencies: ["MacMonitorShared"],
            path: "Sources/FanHelper"
        ),
        .testTarget(
            name: "MacMonitorTests",
            dependencies: ["MacMonitor", "MacMonitorShared"],
            path: "Tests/MacMonitorTests"
        ),
    ]
)
