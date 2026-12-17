import AppKit
import SwiftUI

/// MiniVoiceBar 控制面板视图：
/// 在整合版 MacWidgetHub 中作为「触控悬浮条」Tab 展示全部悬浮控制、光标光圈、辅助功能权限与外设触发设置。
struct MiniVoiceBarDashboardView: View {
    @ObservedObject private var manager = MiniVoiceBarManager.shared
    private let isEmbeddedInHub: Bool

    init(isEmbeddedInHub: Bool = false) {
        self.isEmbeddedInHub = isEmbeddedInHub
    }

    private var dockDescription: String {
        switch manager.dockEdge {
        case .floatingHorizontal:
            return "自由横向悬浮"
        case .left:
            return "吸附屏幕左侧（单列竖排）"
        case .right:
            return "吸附屏幕右侧（单列竖排）"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider().opacity(0.4)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 16) {
                    floatingPanelCard
                    accessibilityCard
                    remoteTriggerCard
                    tipsCard
                }
                .padding(20)
            }

            if !isEmbeddedInHub {
                Divider().opacity(0.4)
                standaloneFooter
            }
        }
        .frame(
            minWidth: 540,
            idealWidth: isEmbeddedInHub ? nil : 600,
            maxWidth: isEmbeddedInHub ? .infinity : 680,
            minHeight: 500,
            idealHeight: isEmbeddedInHub ? nil : 620,
            maxHeight: isEmbeddedInHub ? .infinity : 760
        )
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear {
            manager.refreshAccessibilityStatus()
        }
    }

    // MARK: - Header

    private var headerView: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor.opacity(0.22), Color.blue.opacity(0.12)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)
                Image(systemName: manager.isDictationActive ? "waveform" : "mic.circle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(manager.isDictationActive ? Color.red : Color.accentColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("MiniVoiceBar 语音触控悬浮条")
                        .font(.system(size: 17, weight: .bold))
                    statusBadge(
                        text: manager.isPanelVisible ? "悬浮条已开启" : "悬浮条已隐藏",
                        color: manager.isPanelVisible ? .green : .secondary
                    )
                    if manager.isDictationActive {
                        statusBadge(text: "系统听写录音中", color: .red)
                    }
                }
                Text("专为远程桌面 / 平板触控设计的无焦点悬浮面板、九宫格数字键盘与蓝牙快门听写触发器")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private func statusBadge(text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.14)))
            .foregroundStyle(color)
    }

    // MARK: - 悬浮面板与鼠标光圈控制

    private var floatingPanelCard: some View {
        sectionCard(title: "悬浮工具条与远程光标", systemImage: "rectangle.and.hand.point.up.left.filled") {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("显示无焦点悬浮工具条")
                            .font(.system(size: 13, weight: .medium))
                        Text("当前形态：\(dockDescription) · 点击按钮不会抢占编辑器或终端光标")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { manager.isPanelVisible },
                        set: { show in
                            if show { manager.showPanel() } else { manager.hidePanel() }
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider().padding(.horizontal, 16)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("显示远程鼠标跟随光圈")
                            .font(.system(size: 13, weight: .medium))
                        Text("在鼠标真实落点绘制高对比度亮黄准星，解决远程桌面隐藏指针导致盲点的问题")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { manager.isCursorDotEnabled },
                        set: { manager.setCursorDotEnabled($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider().padding(.horizontal, 16)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("重置悬浮条默认位置")
                            .font(.system(size: 13, weight: .medium))
                        Text("当悬浮条被拖出可视区域或切换屏幕后，一键复位至屏幕右侧中下方")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("重置位置并显示") {
                        manager.resetPanelPosition()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
    }

    // MARK: - 辅助功能权限

    private var accessibilityCard: some View {
        sectionCard(title: "系统辅助功能权限", systemImage: "hand.raised.fill") {
            HStack(spacing: 12) {
                Image(systemName: manager.isAccessibilityGranted ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(manager.isAccessibilityGranted ? Color.green : Color.orange)

                VStack(alignment: .leading, spacing: 2) {
                    Text(manager.isAccessibilityGranted ? "辅助功能权限已开启" : "尚未授予辅助功能权限")
                        .font(.system(size: 13, weight: .semibold))
                    Text("底层 CGEvent 按键注入、系统听写双击 Ctrl 触发与 HID 外设拦截均依赖此权限。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button("刷新状态") {
                        manager.refreshAccessibilityStatus()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    if !manager.isAccessibilityGranted {
                        Button("立即授权") {
                            manager.requestAccessibilityPermission()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    // MARK: - 外设触发听写设置

    private var remoteTriggerCard: some View {
        sectionCard(title: "外设遥控器 / 蓝牙按键触发听写", systemImage: "dot.radiowaves.left.and.right") {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("启用外设单按触发系统听写")
                            .font(.system(size: 13, weight: .medium))
                        Text("支持影石 Insta360 遥控器、蓝牙自拍杆快门及任意自定义键盘按键")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { manager.remoteSettings.isEnabled },
                        set: { manager.setRemoteTriggerEnabled($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider().padding(.horizontal, 16)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("拦截原按键行为")
                            .font(.system(size: 13, weight: .medium))
                        Text("防止按下蓝牙快门（音量+）时误触发 macOS 系统音量调节")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { manager.remoteSettings.swallowOriginalEvent },
                        set: { manager.setSwallowOriginalEvent($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider().padding(.horizontal, 16)

                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("当前绑定触发键")
                            .font(.system(size: 13, weight: .medium))
                        Text(manager.isRecordingRemoteKey ? "等待按下外设或键盘按键..." : manager.remoteSettings.triggerKey.displayName)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(manager.isRecordingRemoteKey ? Color.orange : Color.accentColor)
                    }

                    Spacer()

                    HStack(spacing: 8) {
                        Button(manager.isRecordingRemoteKey ? "取消录制" : "录制按键...") {
                            manager.toggleRecordRemoteKey()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Button("恢复默认（音量+）") {
                            manager.resetRemoteTriggerToDefault()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider().padding(.horizontal, 16)

                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Text("监听状态：\(manager.tapLocationDescription) · 仅「单次短按」触发，自动过滤长按（≥\(manager.remoteSettings.longPressThresholdMs)ms）与双击/三连按（\(manager.remoteSettings.multiTapWindowMs)ms 窗口）。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
    }

    // MARK: - 使用说明

    private var tipsCard: some View {
        sectionCard(title: "触控与交互特性说明", systemImage: "sparkles") {
            VStack(alignment: .leading, spacing: 8) {
                tipRow(icon: "cursorarrow.click.2", text: "无焦点触控：点击悬浮条上的听写、回车、退格、复制/粘贴等按键不会打断当前应用输入焦点。")
                tipRow(icon: "sidebar.right", text: "侧边智能磁吸：拖拽空白区域靠近屏幕左/右边缘松手即可自动贴边并重排为单列竖排，拖回中间恢复横向。")
                tipRow(icon: "number.square", text: "嵌入式数字键盘：点击「数字」按钮展开 0-9 九宫格，支持长按退格连发，输入密码与验证码更顺手。")
                tipRow(icon: "mic.fill", text: "系统听写前提：请在「系统设置 → 键盘 → 听写」中开启听写并将快捷键设为「连按两次 Control 键」。")
            }
            .padding(16)
        }
    }

    private func tipRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(Color.accentColor)
                .frame(width: 16, alignment: .center)
                .padding(.top, 2)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var standaloneFooter: some View {
        HStack {
            Text("MiniVoiceBar 独立版")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
            Spacer()
            Button(role: .destructive) {
                NSApplication.shared.terminate(nil)
            } label: {
                Text("退出 MiniVoiceBar")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // MARK: - Card Container Helper

    private func sectionCard<Content: View>(
        title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
            }

            content()
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(NSColor.controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                )
        }
    }
}
