// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MorphWorkspace",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "MorphApp", sources: ["MorphApp.swift", "PanelPlacement.swift"]),
        .testTarget(name: "PlacementTests", dependencies: ["MorphApp"], path: "tests/PlacementTests")
    ]
)
