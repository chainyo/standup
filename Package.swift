// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "Standup",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "Standup", targets: ["Standup"])
    ],
    targets: [
        .executableTarget(name: "Standup"),
        .testTarget(
            name: "StandupTests",
            dependencies: ["Standup"]
        )
    ]
)
