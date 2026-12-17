// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MiniVoiceBarModule",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "MiniVoiceBarModule",
            targets: ["MiniVoiceBarModule"]
        )
    ],
    dependencies: [
        .package(path: "../../host/WidgetHubKit")
    ],
    targets: [
        .target(
            name: "MiniVoiceBarModule",
            dependencies: [
                .product(name: "WidgetHubKit", package: "WidgetHubKit")
            ],
            path: ".",
            exclude: [
                "StandaloneEntry.swift",
                "Resources",
                "Signing",
                "scripts",
                "build",
                "README.md",
                "module.json",
                "一键部署MiniVoiceBar.command"
            ],
            sources: [
                "Sources",
                "Module/MiniVoiceBarModuleEntry.swift"
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Combine"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("ApplicationServices")
            ]
        )
    ]
)
