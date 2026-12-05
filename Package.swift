// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OPLMacMenuBarKit",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "OPLMacMenuBarKit",
            targets: ["OPLMacMenuBarKit"]
        ),
        .library(
            name: "OPLFleetBridgeKit",
            targets: ["OPLFleetBridgeKit"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1"),
    ],
    targets: [
        .target(
            name: "OPLMacMenuBarKit",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle", condition: .when(platforms: [.macOS])),
            ]
        ),
        .target(
            name: "OPLFleetBridgeKit",
            dependencies: [
                "OPLMacMenuBarKit",
                .product(name: "Sparkle", package: "Sparkle", condition: .when(platforms: [.macOS])),
            ]
        ),
        .testTarget(
            name: "OPLMacMenuBarKitTests",
            dependencies: ["OPLMacMenuBarKit"]
        ),
        .testTarget(
            name: "OPLFleetBridgeKitTests",
            dependencies: ["OPLFleetBridgeKit", "OPLMacMenuBarKit"]
        ),
    ]
)
