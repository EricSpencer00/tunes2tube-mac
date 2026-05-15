// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Tunes2Tube",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Tunes2Tube", targets: ["Tunes2Tube"])
    ],
    targets: [
        .executableTarget(
            name: "Tunes2Tube",
            path: "Sources/Tunes2Tube"
        ),
        .testTarget(
            name: "Tunes2TubeTests",
            dependencies: ["Tunes2Tube"],
            path: "Tests/Tunes2TubeTests"
        )
    ]
)
