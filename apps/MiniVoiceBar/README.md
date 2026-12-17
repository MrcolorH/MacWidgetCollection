# MiniVoiceBar (mac-easy-keyboard)

原生 macOS（Swift + AppKit）轻量级**无焦点悬浮语音/触控面板**框架。

专为在 iPad / 安卓平板通过 **Parsec**、**Moonlight** 或 **macOS 屏幕共享 / 远程桌面** 操控 Mac 时设计，让单手语音输入、常用编辑按键与密码数字输入变得顺手流畅。

---

## 💡 为什么需要 MiniVoiceBar？

在通过平板或便携设备远程控制 Mac 时，常见几大痛点：
1. **呼出软键盘极度繁琐**：很多时候只是想输一两句话或按次回车，却要反复呼出占半个屏幕的虚拟键盘。
2. **普通窗口会抢占焦点**：在很多远程桌面中，只要点击屏幕上的普通窗口，当前打字的应用（如 VS Code、Obsidian、终端、微信等）就会立刻失去焦点，光标直接丢失。
3. **系统听写无法远程感知**：双击 Ctrl 开启听写后，在全屏远程画面中经常看不到听写小图标，不知道到底有没有开始录音。
4. **蓝牙遥控器连点长按误触**：使用影石（Insta360）等微型蓝牙快门或遥控器时，容易因按键抖动误触发音量调节或连续误按。

**MiniVoiceBar 就是为了解决这些痛点而生**：它是一个贴合在屏幕边缘或浮动在工作区旁的小巧工具条，按键不抢光标焦点、自动吸附边框、支持独立展开数字小键盘、双向实时同步系统听写状态，并自带外设防抖状态机。

---

## ✨ 核心特性

### 1. 🎯 绝对不抢占前台焦点 (`nonactivatingPanel`)
- 悬浮面板继承自 `NSPanel` 并配置为 `.nonactivatingPanel`，明确禁止成为 Key/Main 窗口。
- 所有按键指令通过底层 `CGEvent` 注入，**无论光标在任何编辑器、终端还是聊天窗口，点击悬浮条按钮均不会使原程序失焦，光标依然停留在原位**。

### 2. 🧲 智能侧边磁吸与形态自适应
- **横向自由悬浮态**：
  - 默认展示最简功能行：`听写`、`回车`、`退格`、`数字` 与 `展开/折叠`、`隐藏` 按钮。
  - 点击折叠键可平滑展开第二行常用编辑按键：`全选 (⌘A)`、`复制 (⌘C)`、`粘贴 (⌘V)`。
- **左右侧边智能吸附**：
  - 拖拽悬浮条靠近屏幕左/右侧边缘松手即可自动磁吸贴边。
  - 贴边后自动重排为**单列纵向触控列（完整 7 键）**，非常适合双手或单手握持平板时通过大拇指盲操点按。

### 3. 🔢 独立嵌入式虚拟数字键盘 (`NumericKeypadView`)
- 点击「数字」按钮即可展开独立的 **0-9 虚拟数字九宫格小键盘**（含退格连发与回车）。
- 专为输入验证码、PIN 码、密码或数字快捷键设计。
- 展开方向智能自适应：吸附在右侧边时向左延伸，吸附在左侧边时向右延伸，悬浮时向上延伸，始终保证不会超出可视区域。

### 4. 🎙️ 实时双向系统听写状态检测 (`DictationStateMonitor`)
- 内置后台低优先级异步监听机制，通过 `CGWindowListCopyWindowInfo` 监控系统听写浮窗 (`DictationIM`)，并检测默认麦克风硬件采集状态。
- **状态双向同步**：无论是点击悬浮条上的听写按钮、按系统快捷键（双击 Ctrl），还是通过外设遥控器开启听写，悬浮条上的「听写」按钮都会立刻变为**高亮红色录音波形图标**与**「听写中」**文字，录音状态一目了然。

### 5. 🎮 外设遥控器与蓝牙按键监听 (`RemoteTriggerService`)
- 深度适配蓝牙遥控器（如影石 Insta360 遥控器、蓝牙快门、翻页笔、微型脚踏/单手宏键盘等）。
- 挂载于系统 HID 拦截层 (`cghidEventTap`)，默认识别 `volume_increment`（音量+）快门键，并可拦截原事件防止误触发系统音量调节。
- **严格单次短按防抖状态机**：
  - **长按过滤**：按住时间超过阈值（默认 450ms）或系统 repeat 事件会被直接丢弃。
  - **连按过滤**：在判定窗口内（默认 350ms）连续按下的双击、三连击会自动废除单按触发，彻底杜绝蓝牙信号抖动和误触。
- **图形化设置窗口**：在顶部菜单栏图标右键选择「外设触发听写设置...」，可直接一键录制/捕获任意自定义按键。

### 6. 👆 平板远程触控体验深度调优
- **防粘滞命中 (`InstantTapTarget`)**：彻底解决 macOS AppKit 在快速连续触控（`clickCount >= 2`）时将点击强行分发到上一个位置的粘滞 Bug，每次触控严格按真实坐标实时命中。
- **长按退格连发**：退格键（Backspace）支持按住长按自动连发，滑出按钮区域或松手即刻停止。
- **远程防丢包保护**：按压高亮状态带有自动回弹保护，防止远程网络丢包导致按钮卡在按压态。

### 7. 🛡️ 固定本地代码签名，告别权限失效重置
- 开发或更新 macOS 辅助功能应用时，每次覆盖安装往往导致系统的 TCC 辅助功能权限被重置。
- 本项目包含固定本地自签证书机制（`MiniVoiceBar Local Sign`）及一键部署脚本，**仅需在首次运行时授权一次，后续无论怎么重新编译和更新，权限永久保持生效**！

### 8. 💻 顶部菜单栏托管
- 以 Accessory 代理模式运行，不占用 Dock 栏空间。
- 顶部菜单栏图标交互：
  - **左键单击**：一键切换显示 / 隐藏悬浮面板。
  - **右键单击**：弹出菜单，包含显示/隐藏、重置位置、外设按键设置、权限检查与退出应用。

---

## 📂 项目结构

```text
apps/MiniVoiceBar/
├── module.json                                   # MacWidgetCollection 动态发现与打包清单
├── Package.swift                                 # SwiftPM 模块定义
├── StandaloneEntry.swift                         # 独立打包专用 @main 入口与菜单栏托管
├── Module/
│   └── MiniVoiceBarModuleEntry.swift             # WidgetHubKit 模块接入入口
├── Sources/
│   ├── Models/
│   │   ├── ToolbarAction.swift                   # 悬浮面板动作模型（听写、回车、退格、复制、粘贴、全选等）
│   │   └── RemoteTriggerConfig.swift             # 外设触发键数据模型与 UserDefaults 本地持久化
│   ├── Services/
│   │   ├── KeyEventService.swift                 # CGEvent 按键模拟（单键、双击修饰键、序列连招）与权限检查
│   │   ├── DictationStateMonitor.swift           # 系统听写与语音识别进程音频状态实时监听
│   │   ├── RemoteTriggerService.swift            # HID 层外设按键拦截与「严格单次短按」防抖状态机
│   │   └── MiniVoiceBarManager.swift             # 核心服务协调器（同时服务独立版与整合版）
│   └── UI/
│       ├── FloatingPanel.swift                   # 核心 nonactivatingPanel 悬浮窗（防抢焦点、侧边磁吸）
│       ├── ToolbarViewController.swift           # 毛玻璃胶囊布局、动态形态自适应与视图控制器
│       ├── TouchButton.swift                     # 触控级大尺寸圆角按钮（防粘滞、连发、录音激活态）
│       ├── NumericKeypadView.swift               # 可展开的虚拟数字九宫格键盘组件
│       ├── CursorDotOverlay.swift                # 远程鼠标跟随光圈
│       ├── RemoteTriggerSettingsWindowController.swift # 独立版外设触发按键设置窗口
│       └── MiniVoiceBarDashboardView.swift       # MacWidgetHub 整合版 SwiftUI 控制面板
├── Resources/
│   ├── AppIcon.icns                              # 应用图标
│   └── Info.plist                                # macOS Bundle 元信息配置
├── scripts/
│   ├── build.sh                                  # 独立纯净编译、签名与打包脚本
│   ├── install.sh                                # 安装到 /Applications/MiniVoiceBar.app
│   └── setup_cert.sh                             # 本地固定自签证书配置脚本
├── Signing/
│   └── codesign.cnf                              # 本地固定自签证书 OpenSSL 规范配置
├── 一键部署MiniVoiceBar.command                     # 双击即跑的自动化证书配置、编译与安装脚本
└── README.md                                     # 项目说明文档
```

---

## 🚀 快速开始与双模构建

### 方式一：通过仓库根目录总打包器（支持整合打包 & 独立打包）

```bash
# 在 MacWidgetCollection 根目录执行：
# 1. 单独纯净打包 MiniVoiceBar
./package.sh --mode single --apps MiniVoiceBar

# 2. 整合进 MacWidgetHub（单窗口多 Tab）
./package.sh --mode hub --apps MiniVoiceBar
```

### 方式二：双击一键部署（独立版）

在 Finder 中直接双击 `apps/MiniVoiceBar/一键部署MiniVoiceBar.command`，会自动完成固定证书导入、优化编译、签名并安装启动 `/Applications/MiniVoiceBar.app`。

### 方式三：直接运行独立构建脚本

```bash
# 1. （可选）首次配置固定本地签名证书
./apps/MiniVoiceBar/scripts/setup_cert.sh

# 2. 编译并打包到 apps/MiniVoiceBar/build/MiniVoiceBar.app
./apps/MiniVoiceBar/scripts/build.sh

# 3. 编译并直接安装到 /Applications/MiniVoiceBar.app 并启动
./apps/MiniVoiceBar/scripts/build.sh --install
```

---

## ⚙️ 首次使用配置（仅需配置一次）

1. **授予辅助功能权限**：
   - 打开 **系统设置 → 隐私与安全性 → 辅助功能**。
   - 点击 `+` 添加 `/Applications/MiniVoiceBar.app` 并启用开关（模拟按键与外设拦截必须使用此权限）。
   - *注：若使用 `一键部署MiniVoiceBar.command`，后续无论怎么更新都不会再掉权限。*
2. **确认系统听写快捷键**：
   - 打开 **系统设置 → 键盘 → 听写**。
   - 确认 **快捷键** 设置为 **「连按两次 Control 键」**（应用默认通过双击左 Ctrl 键触发系统原生听写）。
3. **（可选）连接蓝牙遥控器**：
   - 在 macOS 蓝牙中配对影石 Insta360 遥控器、蓝牙快门或自拍杆。
   - 默认按下快门键（音量+）即可单次触发听写，长按和双击会自动被状态机过滤。
   - 若使用其他按键，在顶部菜单栏图标右键选择「外设触发听写设置...」进行一键录制。

---

## 🛠️ 自定义扩展

- **修改或新增工具条按键**：
  直接在 `Sources/Models/ToolbarAction.swift` 的 `ToolbarActionRegistry` 中修改。支持单键、组合键以及带延迟的宏连招序列：
  ```swift
  // 示例：添加一键清空动作（Cmd+A -> 延迟30ms -> Delete）
  ToolbarAction(
      id: "clear_all",
      title: "清空",
      symbolName: "trash",
      keyStroke: .sequence([
          (keyCode: 0, flags: .maskCommand, delayMs: 30),
          (keyCode: 51, flags: [], delayMs: 0)
      ])
  )
  ```
- **微调防抖与长按阈值**：
  在 `Sources/Models/RemoteTriggerConfig.swift` 的 `RemoteTriggerSettings.default` 中调整 `multiTapWindowMs`（默认 350ms）与 `longPressThresholdMs`（默认 450ms）。

---

## 📄 开源许可证

本项目基于 MIT 协议开源。
