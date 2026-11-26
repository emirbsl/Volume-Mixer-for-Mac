// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "VolumeMixer",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "VolumeMixer",
            targets: ["VolumeMixer"]
        )
    ],
    targets: [
        .executableTarget(
            name: "VolumeMixer",
            path: "Sources/VolumeMixer"
        ),
        .testTarget(
            name: "VolumeMixerTests",
            dependencies: ["VolumeMixer"],
            path: "Tests/VolumeMixerTests"
        )
    ]
)
