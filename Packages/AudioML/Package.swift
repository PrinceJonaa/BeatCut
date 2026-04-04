// swift-tools-version: 6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "AudioML",
    platforms: [
        .iOS(.v18)
    ],
    products: [
        .library(
            name: "AudioML",
            targets: ["AudioML"]
        ),
    ],
    targets: [
        .target(
            name: "AudioML",
            dependencies: [],
            path: "Sources/AudioML",
            resources: [
                .copy("../../Resources/Models")
            ]
        ),
        .testTarget(
            name: "AudioMLTests",
            dependencies: ["AudioML"],
            path: "Tests/AudioMLTests"
        ),
    ]
)
