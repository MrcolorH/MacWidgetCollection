import SwiftUI

/// 集成宿主的运行上下文
public struct WidgetHubContext {
    /// true 表示当前运行在集成宿主 MacWidgetHub 内，模块应隐藏开机自启等应用级通用设置
    public let isEmbeddedInHub: Bool

    public init(isEmbeddedInHub: Bool = true) {
        self.isEmbeddedInHub = isEmbeddedInHub
    }
}

/// 所有可集成到 MacWidgetHub 的功能模块均需实现此协议
public protocol WidgetAppModule {
    /// 模块唯一标识（如 "FocusTime"）
    static var id: String { get }
    /// Tab 显示名称（如 "专注时间"）
    static var title: String { get }
    /// 简短描述
    static var subtitle: String { get }
    /// SF Symbols 图标名
    static var systemImage: String { get }
    /// 可选：用于桌面小组件点击跳转的 URL Scheme（如 "focustime"）
    static var urlScheme: String? { get }
    /// 可选：该模块关联的 WidgetKit kind 列表（用于点击未配置 widgetURL 的小组件时自动切换 Tab）
    static var widgetKinds: [String] { get }

    init()

    /// 启动模块后台服务（如定时器、硬件监听、数据采集等）
    func startBackgroundServices()

    /// 构造模块主面板视图
    @MainActor func makeRootView(context: WidgetHubContext) -> AnyView
}

public extension WidgetAppModule {
    static var urlScheme: String? { nil }
    static var widgetKinds: [String] { [] }
}
