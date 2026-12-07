# MacWidgetCollection 模块接入标准化规范

本规范定义了如何向 `apps/<AppName>/` 新增原生 macOS 小组件应用，使其**同时具备以下两种能力**：
1. **独立纯净打包**：可通过自身构建脚本单独编译为纯净的单体 `.app`。
2. **动态自选整合**：可被根目录 `./package.sh` 自动扫描发现，并按需勾选集成到单窗口多 Tab 的 `MacWidgetHub.app` 中。

---

## 1. 目录结构标准

每个新应用必须放在 `apps/<AppName>/` 下，推荐结构如下：

```text
apps/<AppName>/
├── module.json                    # 【必需】动态发现与打包清单
├── build.sh (或 scripts/build.sh) # 【必需】独立纯净打包脚本
├── Module/
│   └── <AppName>ModuleEntry.swift # 【必需】实现 WidgetHubKit.WidgetAppModule 协议
├── StandaloneEntry.swift          # 独立打包专用的 @main 与 NSApplicationDelegate（不编入 Hub）
├── ...                            # 业务源码、共享数据模型、WidgetExtension 等
└── README.md                      # 应用说明文档
```

---

## 2. 入口与核心解耦规范（双模关键）

1. **禁止在共享核心源码中写 `@main`**
   - `@main`、`NSApplicationDelegate`、`NSStatusItem`、主 `NSWindow` 创建逻辑必须放在独立入口文件（例如 `StandaloneEntry.swift` 或 `AppDelegate.swift` + `*App.swift`）中。
   - 独立打包脚本编译全部业务源码 + 独立入口；`module.json` 的 `sources` 只列业务核心源码 + `Module/<AppName>ModuleEntry.swift`。
2. **Swift 模块命名空间隔离**
   - 整合构建时，每个模块会被 `swiftc` 单独编译为一个独立的 Swift Module（由 `module.json` 中的 `moduleName` 指定）。
   - 供宿主访问的根视图、入口类必须声明为 `public`（如 `public final class <AppName>ModuleEntry: WidgetAppModule`）。
3. **上下文感知与通用配置收敛（`WidgetHubContext`）**
   - 实现 `makeRootView(context: WidgetHubContext) -> AnyView`。
   - 当 `context.isEmbeddedInHub == true` 时（运行在整合版 `MacWidgetHub` 中）：
     - **必须隐藏**应用级通用配置，包括但不限于：**开机自启开关（SMAppService）**、**退出整个应用按钮**、**关闭窗口隐形托盘提示**。这些通用能力由宿主「通用设置」Tab 统一管理。
     - 界面容器应自适应拉伸（`.frame(maxWidth: .infinity, maxHeight: .infinity)`），避免硬编码固定窗口尺寸导致多 Tab 切换时布局错位。
   - 当 `context.isEmbeddedInHub == false` 时（独立纯净版）：保留完整的独立应用设置与退出交互。

---

## 3. `WidgetAppModule` 协议实现模板

在 `apps/<AppName>/Module/<AppName>ModuleEntry.swift` 中实现：

```swift
import SwiftUI
import WidgetHubKit

public final class <AppName>ModuleEntry: WidgetAppModule {
    public static let id = "<AppName>"
    public static let title = "<Tab 显示短标题>"
    public static let subtitle = "<一句话功能描述>"
    public static let systemImage = "<SF Symbols 图标名>"
    public static let urlScheme: String? = "<小写 scheme，无则 nil>"

    public required init() {}

    public func startBackgroundServices() {
        // 启动后台定时器 / 硬件监听 / 数据采集服务（注意不要在这里创建窗口或 NSStatusItem）
    }

    @MainActor
    public func makeRootView(context: WidgetHubContext) -> AnyView {
        AnyView(YourMainView(isEmbeddedInHub: context.isEmbeddedInHub))
    }
}
```

---

## 4. `module.json` 清单规范

放置在 `apps/<AppName>/module.json`，`./package.sh` 会自动扫描所有 `apps/*/module.json`：

```json
{
  "id": "MyWidgetApp",
  "displayName": "我的小组件 (MyWidgetApp)",
  "description": "一句话功能简介（显示在终端勾选列表）",
  "packagePath": "apps/MyWidgetApp",
  "moduleName": "MyWidgetAppModule",
  "entryClass": "MyWidgetAppModuleEntry",
  "sources": [
    "apps/MyWidgetApp/Models.swift",
    "apps/MyWidgetApp/MainView.swift",
    "apps/MyWidgetApp/Module/MyWidgetAppModuleEntry.swift"
  ],
  "frameworks": [
    "AppKit",
    "SwiftUI",
    "WidgetKit"
  ],
  "standaloneBuildScript": "apps/MyWidgetApp/build.sh",
  "standaloneAppOutput": "apps/MyWidgetApp/build/MyWidgetApp.app",
  "entitlements": {
    "applicationGroups": [
      "group.com.local.MyWidgetApp"
    ]
  },
  "infoPlist": {
    "urlSchemes": [
      "mywidgetapp"
    ],
    "usageDescriptions": {
      "NSBluetoothAlwaysUsageDescription": "如有隐私权限声明写在这里，无则省略"
    }
  },
  "widgetExtension": {
    "bundleName": "MyWidgetExtension.appex",
    "bundleIdSuffix": "Widget",
    "entitlements": "apps/MyWidgetApp/Widget.entitlements",
    "buildMode": "fromStandaloneOutput"
  }
}
```

### 关键字段说明
- **`sources`**：相对仓库根目录的路径列表，**不能包含**独立打包的 `@main` 入口文件和 WidgetExtension 文件。
- **`entitlements.applicationGroups`**：模块与小组件共享数据的 App Group。整合打包时会自动合并所有选中模块的 App Group 到宿主 `MacWidgetHub`。
- **`widgetExtension.buildMode = "fromStandaloneOutput"`**：整合打包时会直接从 `standaloneAppOutput/Contents/PlugIns/<bundleName>` 提取编译好的 `.appex`（若尚未构建会自动触发一次 `standaloneBuildScript`），自动改写其 `CFBundleIdentifier` 为 `com.local.MacWidgetHub.<bundleIdSuffix>` 并重签名，因此无论小组件内部是否使用 ObjC Hook 或 AppIntents 均可无缝集成。
- **小组件禁止硬编码宿主路径与 Bundle ID**：Widget Extension（如 `AppIntent`）如果需要拉起或检测主程序进程，**严禁**写死 `/Applications/<AppName>.app` 或 `com.local.<AppName>`，必须通过 `Bundle.main.bundleURL` 向上三级（`PlugIns` → `Contents` → `*.app`）动态获取宿主 App 路径和 `Bundle(url: hostAppURL)?.bundleIdentifier`，以同时兼容独立版和整合版。
- **数据存储路径**：主模块与 Widget Extension 之间建议使用显式 `FileManager` App Group / `Application Support/<AppName>` 固定路径，避免强依赖 `Bundle.main.bundleIdentifier`（否则独立版与整合版的 Bundle ID 不同会导致数据不互通）。

---

## 5. 新模块接入验收清单

1. 运行 `./package.sh --list`，确认新模块出现在动态清单中。
2. 运行独立打包脚本（或 `./package.sh --mode single --apps <AppName>`），确认可独立产出纯净 `.app`。
3. 运行 `./package.sh --mode hub --apps <AppName>` 与 `./package.sh --mode hub --all`，确认整合编译通过且 `codesign --verify --deep --strict dist/MacWidgetHub.app` 校验无误。
