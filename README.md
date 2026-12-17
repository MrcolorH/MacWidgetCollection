# Mac 小组件 App 合集（Mac Widget Apps Collection）

这是一个专为 **macOS** 打造的原生轻量级桌面小组件应用合集，均采用纯原生 Swift / SwiftUI + WidgetKit 开发，无需臃肿的第三方运行时，支持**独立纯净打包**与**终端自选整合打包（单窗口多 Tab）**两种模式。

---

## 📦 已收录应用

| 应用 | 目录 | 简介 |
| --- | --- | --- |
| **外设电量 (MacBatteryTray)** | [`apps/MacBatteryTray`](./apps/MacBatteryTray) | 2.4G 无线外设与蓝牙多设备电量监控看板，支持桌面电池环小组件 |
| **专注时间 (FocusTime)** | [`apps/FocusTime`](./apps/FocusTime) | 前台应用真实使用时长统计工具，高仿原生屏幕时间界面与桌面小组件，天然免疫动态壁纸抢占 |
| **触控悬浮条 (MiniVoiceBar)** | [`apps/MiniVoiceBar`](./apps/MiniVoiceBar) | 无焦点悬浮语音/触控面板、九宫格数字键盘与蓝牙外设单按听写触发工具（原 [mac-easy-keyboard](https://github.com/MrcolorH/mac-easy-keyboard)） |

---

## 📁 仓库目录结构

```text
.
├── README.md                  # 合集总览文档
├── AGENTS.md                  # AI 助手仓库规范指引
├── MODULE_SPEC.md             # 新应用模块化接入与打包标准规范
├── package.sh                 # 终端交互式 / CLI 动态自选打包脚本
├── scripts/
│   └── package_cli.py         # 打包器核心逻辑（动态扫描 module.json）
├── host/
│   ├── WidgetHubKit/          # 统一模块协议 (WidgetAppModule)
│   └── MacWidgetHub/          # 单窗口多 Tab 集成宿主壳（含全局通用设置）
├── apps/
│   ├── MacBatteryTray/        # 外设电量 App 源码、module.json 与独立构建脚本
│   ├── FocusTime/             # 专注时间 App 源码、module.json 与独立构建脚本
│   └── MiniVoiceBar/          # 触控悬浮条 App 源码、module.json 与独立构建脚本
└── dist/                      # 统一打包输出目录
```

---

## 🛠️ 快速构建

### 方式一：使用总打包脚本（推荐，支持交互式勾选）

```bash
# 交互式模式：终端动态扫描可用 App，方向键/空格自由勾选“整合打包”或“单独纯净打包”
./package.sh

# 查看当前动态扫描到的可用模块清单
./package.sh --list

# CLI 快捷命令：按需整合打包为单窗口多 Tab 的 MacWidgetHub.app 并安装
./package.sh --mode hub --apps FocusTime,MacBatteryTray,MiniVoiceBar --install

# CLI 快捷命令：全量整合打包
./package.sh --mode hub --all

# CLI 快捷命令：单独纯净打包指定 App
./package.sh --mode single --apps FocusTime
```

> 整合打包为 `MacWidgetHub.app` 时，**开机自启、刷新全部小组件、退出应用**等应用级通用配置会统一收敛到宿主的「通用设置」Tab 中，各功能 Tab 内不再重复显示。

### 方式二：直接运行各自独立构建脚本（纯净单体打包）

```bash
# 构建外设电量 (MacBatteryTray)
./apps/MacBatteryTray/scripts/build.sh

# 构建并安装专注时间 (FocusTime)
./apps/FocusTime/build.sh --install

# 构建触控悬浮条 (MiniVoiceBar)
./apps/MiniVoiceBar/scripts/build.sh
```

---

## 🧩 新增应用与开发规范

向本仓库新增小组件应用时，请严格遵循 [MODULE_SPEC.md](./MODULE_SPEC.md)（AI 助手请同时参考 [AGENTS.md](./AGENTS.md)），确保新应用同时支持**独立纯净打包**与被 `./package.sh` **动态发现集成**。

---

## 📄 开源协议

本仓库基于 MIT 协议开源。
