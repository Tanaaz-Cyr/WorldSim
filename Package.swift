// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WorldSim",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "WorldSim", targets: ["WorldSim"])
    ],
    targets: [
        .executableTarget(
            name: "WorldSim",
            path: "Sources/WorldSim",
            swiftSettings: [
                .unsafeFlags(["-Ounchecked"], .when(configuration: .release))
            ]
        )
    ]
)
