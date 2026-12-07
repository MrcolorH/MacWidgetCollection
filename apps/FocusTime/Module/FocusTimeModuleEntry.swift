import SwiftUI
import WidgetHubKit

public final class FocusTimeModuleEntry: WidgetAppModule {
    public static let id = "FocusTime"
    public static let title = "专注时间"
    public static let subtitle = "前台应用真实使用时长统计与桌面小组件"
    public static let systemImage = "hourglass"
    public static let urlScheme: String? = "focustime"
    public static let widgetKinds: [String] = ["FocusTimeWidget"]

    private let model = FocusAppModel()

    public required init() {}

    public func startBackgroundServices() {
        model.startTracking()
    }

    @MainActor
    public func makeRootView(context: WidgetHubContext) -> AnyView {
        AnyView(ScreenTimeMainView(model: model))
    }
}
