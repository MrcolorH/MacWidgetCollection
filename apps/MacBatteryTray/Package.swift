// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacBatteryTrayModule",
    platforms: [
        .macOS("15.0")
    ],
    products: [
        .library(
            name: "MacBatteryTrayModule",
            targets: ["MacBatteryTrayModule"]
        )
    ],
    dependencies: [
        .package(path: "../../host/WidgetHubKit")
    ],
    targets: [
        .target(
            name: "MacBatteryTrayModule",
            dependencies: [
                .product(name: "WidgetHubKit", package: "WidgetHubKit")
            ],
            path: ".",
            exclude: [
                "BatteryControlExtension",
                "MacBatteryTray.xcodeproj",
                "MacBatteryTray/App/AppDelegate.swift",
                "MacBatteryTray/App/MacBatteryTrayApp.swift",
                "MacBatteryTray/Info.plist",
                "MacBatteryTray/MacBatteryTray.entitlements",
                "MacBatteryTray/Resources",
                "scripts",
                "build",
                "project.yml",
                "README.md",
                "项目初始化.md",
                "module.json"
            ],
            sources: [
                "Shared",
                "MacBatteryTray/Drivers",
                "MacBatteryTray/Engine",
                "MacBatteryTray/App/MainDashboardView.swift",
                "Module/MacBatteryTrayModuleEntry.swift"
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Combine"),
                .linkedFramework("IOKit"),
                .linkedFramework("WidgetKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UserNotifications")
            ]
        )
    ]
)
