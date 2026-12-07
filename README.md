# Mac 小组件 App 合集（Mac Widget Apps Collection）

这是一个专为 **macOS** 打造的原生轻量级桌面小组件应用合集，均采用纯原生 Swift / SwiftUI + WidgetKit 开发，无需臃肿的第三方运行时，可直接在本地通过命令行一键编译打包与签名使用。

---

## 📦 已收录应用

| 应用 | 目录 | 简介 |
| --- | --- | --- |
| **外设电量 (MacBatteryTray)** | [`apps/MacBatteryTray`](./apps/MacBatteryTray) | 2.4G 无线外设与蓝牙多设备电量监控看板，支持桌面电池环小组件 |
| **专注时间 (FocusTime)** | [`apps/FocusTime`](./apps/FocusTime) | 前台应用真实使用时长统计工具，高仿原生屏幕时间界面与桌面小组件，天然免疫动态壁纸抢占 |

---

## 📁 仓库目录结构

```text
.
├── README.md                  # 合集总览文档
└── apps/
    ├── MacBatteryTray/        # 外设电量 App 源码与构建脚本
    └── FocusTime/             # 专注时间 App 源码与构建脚本
```

以后新增的 macOS 小组件 App，只需在 `apps/<AppName>/` 下新建独立子目录即可，互不干扰。

---

## 🛠️ 快速构建

进入对应子目录运行各自的构建脚本即可：

```bash
# 构建外设电量 (MacBatteryTray)
cd apps/MacBatteryTray
./scripts/build.sh

# 构建并安装专注时间 (FocusTime)
cd apps/FocusTime
./build.sh --install
```

---

## 📄 开源协议

本仓库基于 MIT 协议开源。
