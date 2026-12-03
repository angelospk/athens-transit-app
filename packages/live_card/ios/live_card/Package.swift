// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "live_card",
    platforms: [
        .iOS("13.0")
    ],
    products: [
        .library(name: "live-card", targets: ["live_card"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "live_card",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ]
        )
    ]
)
