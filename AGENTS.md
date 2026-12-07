# AGENTS.md - 仓库架构与 AI 开发规范

本文件供所有 AI 编程助手（Antigravity、Claude Code、Cursor、Codex 等）在分析、修改或向本仓库新增 macOS 小组件应用时自动读取并严格遵守。

## 仓库核心架构

本仓库是一个**纯原生 Swift / SwiftUI + WidgetKit 的 macOS 小组件应用合集**，支持双模构建：
1. **独立纯净打包**：`apps/<AppName>/` 下的每个应用都可独立编译为单一 `.app`。
2. **动态自选整合打包**：根目录 `./package.sh`（调用 `scripts/package_cli.py`）动态扫描 `apps/*/module.json`，允许用户在终端自选任意组合的模块，编译为一个**单窗口多 Tab** 的集成应用 `dist/MacWidgetHub.app`。

### 关键目录
- `host/WidgetHubKit/`：定义 `WidgetAppModule` 协议与 `WidgetHubContext`。
- `host/MacWidgetHub/`：单窗口多 Tab 集成宿主壳，包含统一的「通用设置」Tab（统一管理开机自启 `SMAppService.mainApp`、全部小组件刷新、退出应用）。
- `apps/<AppName>/`：各个独立功能应用目录。
- `scripts/package_cli.py` & `package.sh`：终端交互式与 CLI 打包器（纯 `swiftc` 模块化编译，不依赖完整 Xcode.app，仅需 Xcode Command Line Tools）。

## 新增或修改 App 时的强制规范

1. **必须先阅读详细规范**：[MODULE_SPEC.md](./MODULE_SPEC.md)。
2. **禁止破坏独立打包能力**：每个 App 必须保留自己的独立构建脚本与独立 `@main` 入口，不能将 `WidgetHubKit` 强绑定进独立打包产物。
3. **通用配置收敛**：如果应用包含“开机自启”、“退出应用”、“隐藏 Dock 后台守护”等应用级配置，必须通过 `WidgetHubContext.isEmbeddedInHub` 判断：当为 `true` 时隐藏这些控件，交由 `MacWidgetHub` 统一管理。
4. **不要在 `package.sh` 中硬编码任何 App 名称**：所有发现逻辑必须通过 `apps/*/module.json` 驱动。
5. **变更后必须验证三种构建**：
   - 独立构建：`./apps/<AppName>/build.sh`（或 `scripts/build.sh`）
   - 单模块集成：`./package.sh --mode hub --apps <AppName>`
   - 全量集成：`./package.sh --mode hub --all` 及 `codesign --verify --deep --strict dist/MacWidgetHub.app`
