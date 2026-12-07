import SwiftUI
import WidgetHubKit

public final class MacBatteryTrayModuleEntry: WidgetAppModule {
    public static let id = "MacBatteryTray"
    public static let title = "外设电量"
    public static let subtitle = "2.4G 无线外设与蓝牙多设备电量监控看板"
    public static let systemImage = "battery.100.bolt"
    public static let urlScheme: String? = "macbatterytray"
    public static let widgetKinds: [String] = ["com.local.MacBatteryTray.BatteryDesktopWidget"]

    public required init() {}

    public func startBackgroundServices() {
        BatteryNotificationManager.shared.setup()
        HIDBatteryManager.shared.start()
    }

    @MainActor
    public func makeRootView(context: WidgetHubContext) -> AnyView {
        AnyView(MainDashboardView(isEmbeddedInHub: context.isEmbeddedInHub))
    }
}
