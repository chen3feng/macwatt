// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacWatt",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "MacWatt", targets: ["MacWatt"])
    ],
    targets: [
        .executableTarget(
            name: "MacWatt",
            path: "Sources/MacWatt"
        ),
        .testTarget(
            name: "MacWattTests",
            dependencies: ["MacWatt"],
            path: "Tests/MacWattTests"
        )
    ]
)
