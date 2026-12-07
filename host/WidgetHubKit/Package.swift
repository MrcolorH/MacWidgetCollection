// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WidgetHubKit",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "WidgetHubKit",
            targets: ["WidgetHubKit"]
        )
    ],
    targets: [
        .target(
            name: "WidgetHubKit",
            path: "Sources/WidgetHubKit"
        )
    ]
)
