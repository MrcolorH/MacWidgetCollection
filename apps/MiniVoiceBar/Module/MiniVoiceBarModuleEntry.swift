import SwiftUI
import WidgetHubKit

public final class MiniVoiceBarModuleEntry: WidgetAppModule {
    public static let id = "MiniVoiceBar"
    public static let title = "触控悬浮条"
    public static let subtitle = "无焦点悬浮语音/触控面板、数字键盘与外设听写触发"
    public static let systemImage = "mic.circle.fill"
    public static let urlScheme: String? = "minivoicebar"
    public static let widgetKinds: [String] = []

    public required init() {}

    public func startBackgroundServices() {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                MiniVoiceBarManager.shared.start()
            }
        } else {
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    MiniVoiceBarManager.shared.start()
                }
            }
        }
    }

    @MainActor
    public func makeRootView(context: WidgetHubContext) -> AnyView {
        AnyView(MiniVoiceBarDashboardView(isEmbeddedInHub: context.isEmbeddedInHub))
    }
}
