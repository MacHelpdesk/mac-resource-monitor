// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MacResourceMonitor",
    defaultLocalization: "zh-Hant",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "ResourceMonitorCore"),
        .executableTarget(name: "MacResourceMonitor", dependencies: ["ResourceMonitorCore"]),
        .testTarget(name: "ResourceMonitorCoreTests", dependencies: ["ResourceMonitorCore"]),
    ]
)
