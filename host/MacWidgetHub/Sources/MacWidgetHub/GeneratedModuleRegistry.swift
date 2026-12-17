import WidgetHubKit
import FocusTimeModule
import MacBatteryTrayModule
import MiniVoiceBarModule

/// 由打包脚本 (package.sh) 根据用户勾选的模块自动生成，请勿手动修改
enum GeneratedModuleRegistry {
    static let modules: [any WidgetAppModule.Type] = [
        FocusTimeModuleEntry.self,
        MacBatteryTrayModuleEntry.self,
        MiniVoiceBarModuleEntry.self
    ]
}
