// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Thor",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ThorCore"),
        .executableTarget(name: "Thor", dependencies: ["ThorCore"]),
        .testTarget(name: "ThorCoreTests", dependencies: ["ThorCore"]),
        .testTarget(name: "ThorTests", dependencies: ["Thor", "ThorCore"]),
    ]
)
