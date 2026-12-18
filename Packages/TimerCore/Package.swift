// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TimerCore",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "TimerCore", targets: ["TimerCore"]),
    ],
    targets: [
        .target(name: "TimerCore"),
        .testTarget(name: "TimerCoreTests", dependencies: ["TimerCore"]),
    ]
)
