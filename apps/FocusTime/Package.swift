// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FocusTimeModule",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "FocusTimeModule",
            targets: ["FocusTimeModule"]
        )
    ],
    dependencies: [
        .package(path: "../../host/WidgetHubKit")
    ],
    targets: [
        .target(
            name: "FocusTimeModule",
            dependencies: [
                .product(name: "WidgetHubKit", package: "WidgetHubKit")
            ],
            path: ".",
            exclude: [
                "StandaloneEntry.swift",
                "FocusWidget.swift",
                "make_icon.swift",
                "build.sh",
                "README.md",
                "AppInfo.plist",
                "WidgetInfo.plist",
                "App.entitlements",
                "Widget.entitlements",
                "module.json",
                "build"
            ],
            sources: [
                "SharedModels.swift",
                "AppMain.swift",
                "Module/FocusTimeModuleEntry.swift"
            ]
        )
    ]
)
