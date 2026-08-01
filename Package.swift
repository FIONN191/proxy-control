// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ProxyControl",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "ProxyControlCore", targets: ["ProxyControlCore"]),
        .executable(name: "ProxyControlApp", targets: ["ProxyControlApp"]),
    ],
    targets: [
        .target(name: "ProxyControlCore"),
        .executableTarget(
            name: "ProxyControlApp",
            dependencies: ["ProxyControlCore"]
        ),
        .testTarget(
            name: "ProxyControlCoreTests",
            dependencies: ["ProxyControlCore"]
        ),
    ]
)
