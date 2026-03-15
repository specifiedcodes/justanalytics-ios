// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "JustAnalytics",
    platforms: [
        .iOS(.v15),
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "JustAnalytics",
            targets: ["JustAnalytics"]
        )
    ],
    targets: [
        .target(
            name: "JustAnalytics",
            path: "Sources/JustAnalytics"
        ),
        .testTarget(
            name: "JustAnalyticsTests",
            dependencies: ["JustAnalytics"],
            path: "Tests/JustAnalyticsTests"
        )
    ]
)
