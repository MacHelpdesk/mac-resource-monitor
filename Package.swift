// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MacResourceMonitor",
    defaultLocalization: "zh-Hant",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/StatSwift/StatSwiftNonparametricRegression.git", revision: "42f7c7b08a37c40e4100d21292c373e61c218bfa"),
    ],
    targets: [
        .target(name: "ResourceMonitorCore", dependencies: [.product(name: "StatSwiftNonparametricRegression", package: "StatSwiftNonparametricRegression")]),
        .executableTarget(name: "MacResourceMonitor", dependencies: ["ResourceMonitorCore"]),
        .testTarget(name: "ResourceMonitorCoreTests", dependencies: ["ResourceMonitorCore"]),
    ]
)
