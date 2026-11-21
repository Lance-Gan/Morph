// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MorphWorkspace",
    platforms: [.macOS(.v14)],
    products: [.library(name: "ConversionCore", targets: ["ConversionCore"])],
    targets: [
        .target(name: "ConversionCore"),
        .testTarget(name: "ConversionCoreTests", dependencies: ["ConversionCore"], path: "tests/ConversionCoreTests"),
        .executableTarget(name: "MorphApp", dependencies: ["ConversionCore"]),
        .testTarget(name: "PanelTests", dependencies: ["MorphApp", "ConversionCore"], path: "tests/PanelTests"),
        .testTarget(name: "PlacementTests", dependencies: ["MorphApp"], path: "tests/PlacementTests")
    ]
)
