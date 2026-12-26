// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "Haze",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "Haze", targets: ["HazeApp"])
    ],
    targets: [
        .executableTarget(
            name: "HazeApp",
            dependencies: ["HazeEngine", "HazeUI"],
            path: "Sources/HazeApp"
        ),
        .target(
            name: "HazeEngine",
            path: "Sources/HazeEngine"
        ),
        .target(
            name: "HazeUI",
            dependencies: ["HazeEngine"],
            path: "Sources/HazeUI"
        ),
        .testTarget(
            name: "HazeEngineTests",
            dependencies: ["HazeEngine"],
            path: "Tests/HazeEngineTests"
        ),
        .testTarget(
            name: "HazeUITests",
            dependencies: ["HazeUI"],
            path: "Tests/HazeUITests"
        )
    ]
)
