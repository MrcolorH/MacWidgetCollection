import AppKit
import ServiceManagement
import SwiftUI
import WidgetHubKit
import WidgetKit

// MARK: - Hub State

@MainActor
final class HubAppState: ObservableObject {
    struct LoadedModule: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let systemImage: String
        let urlScheme: String?
        let widgetKinds: [String]
        let instance: any WidgetAppModule
    }

    @Published var selectedTab: String = ""
    @Published var autoLaunchEnabled: Bool = (SMAppService.mainApp.status == .enabled)
    @Published var statusMessage: String? = nil

    let modules: [LoadedModule]
    private var cachedViews: [String: AnyView] = [:]

    static let settingsTabID = "__hub_settings__"

    init() {
        let loaded = GeneratedModuleRegistry.modules.map { type in
            LoadedModule(
                id: type.id,
                title: type.title,
                subtitle: type.subtitle,
                systemImage: type.systemImage,
                urlScheme: type.urlScheme,
                widgetKinds: type.widgetKinds,
                instance: type.init()
            )
        }
        self.modules = loaded
        self.selectedTab = loaded.first?.id ?? Self.settingsTabID
    }

    func startAllBackgroundServices() {
        for mod in modules {
            mod.instance.startBackgroundServices()
        }
    }

    func view(for module: LoadedModule) -> AnyView {
        if let existing = cachedViews[module.id] {
            return existing
        }
        let created = module.instance.makeRootView(context: WidgetHubContext(isEmbeddedInHub: true))
        cachedViews[module.id] = created
        return created
    }

    func selectModule(forURL url: URL) {
        guard let scheme = url.scheme?.lowercased() else { return }
        if let matched = modules.first(where: { $0.urlScheme?.lowercased() == scheme }) {
            selectedTab = matched.id
        }
    }

    func selectModule(forUserActivity userActivity: NSUserActivity) {
        let activityType = userActivity.activityType.lowercased()
        let infoText = (userActivity.userInfo?.values.map { "\($0)" }.joined(separator: " ") ?? "").lowercased()

        // 1. 优先精确匹配各模块声明的 widgetKinds
        if let matched = modules.first(where: { mod in
            mod.widgetKinds.contains { kind in
                let k = kind.lowercased()
                return activityType == k || activityType.contains(k) || infoText.contains(k)
            }
        }) {
            selectedTab = matched.id
            return
        }

        // 2. 兜底匹配模块 ID（即使未显式声明 widgetKinds 也能命中）
        if let fallback = modules.first(where: { mod in
            let idLower = mod.id.lowercased()
            return activityType.contains(idLower) || infoText.contains(idLower)
        }) {
            selectedTab = fallback.id
        }
    }

    func toggleAutoLaunch(_ enable: Bool) {
        do {
            if enable {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            autoLaunchEnabled = (SMAppService.mainApp.status == .enabled)
            statusMessage = nil
        } catch {
            autoLaunchEnabled = (SMAppService.mainApp.status == .enabled)
            statusMessage = "开机自启设置失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - Main Single-Window Multi-Tab View

struct HubMainView: View {
    @ObservedObject var state: HubAppState

    var body: some View {
        VStack(spacing: 0) {
            // 顶部紧凑 Tab 导航栏
            HStack(spacing: 6) {
                ForEach(state.modules) { mod in
                    HubTabButton(
                        title: mod.title,
                        systemImage: mod.systemImage,
                        isSelected: state.selectedTab == mod.id
                    ) {
                        state.selectedTab = mod.id
                    }
                }

                Spacer()

                HubTabButton(
                    title: "通用设置",
                    systemImage: "gearshape.fill",
                    isSelected: state.selectedTab == HubAppState.settingsTabID
                ) {
                    state.selectedTab = HubAppState.settingsTabID
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)

            Divider()

            // 内容区域（保持已加载模块视图状态）
            ZStack {
                ForEach(state.modules) { mod in
                    state.view(for: mod)
                        .opacity(state.selectedTab == mod.id ? 1 : 0)
                        .allowsHitTesting(state.selectedTab == mod.id)
                }

                if state.selectedTab == HubAppState.settingsTabID {
                    HubSettingsView(state: state)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 640, minHeight: 600)
    }
}

private struct HubTabButton: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? Color.accentColor.opacity(0.35) : Color.clear, lineWidth: 1)
            )
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary.opacity(0.8))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }
}

// MARK: - Unified Global Settings Tab

private struct HubSettingsView: View {
    @ObservedObject var state: HubAppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("应用通用设置")
                        .font(.system(size: 20, weight: .bold))
                    Text("集成版共用一套应用级生命周期与系统权限，无需在各个模块重复配置。")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                // 通用开关卡片
                VStack(spacing: 0) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("开机自动启动后台守护")
                                .font(.system(size: 13, weight: .medium))
                            Text("登录 macOS 后自动在后台启动所有已集成模块并持续刷新桌面小组件")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { state.autoLaunchEnabled },
                            set: { state.toggleAutoLaunch($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    Divider().padding(.horizontal, 16)

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("立即刷新全部桌面小组件")
                                .font(.system(size: 13, weight: .medium))
                            Text("通知系统 WidgetKit 重新加载所有已集成小组件的最新时间线")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("立即刷新") {
                            WidgetCenter.shared.reloadAllTimelines()
                            state.statusMessage = "已触发所有桌面小组件刷新"
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(NSColor.controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                )

                if let msg = state.statusMessage {
                    Text(msg)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }

                // 已集成模块清单
                VStack(alignment: .leading, spacing: 8) {
                    Text("已集成功能模块 (\(state.modules.count))")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)

                    VStack(spacing: 0) {
                        ForEach(Array(state.modules.enumerated()), id: \.element.id) { index, mod in
                            if index > 0 {
                                Divider().padding(.horizontal, 16)
                            }
                            HStack(spacing: 12) {
                                Image(systemName: mod.systemImage)
                                    .font(.system(size: 15))
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(mod.title)
                                        .font(.system(size: 13, weight: .medium))
                                    Text(mod.subtitle)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(mod.id)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(NSColor.controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                    )
                }

                HStack {
                    Spacer()
                    Button(role: .destructive) {
                        NSApp.terminate(nil)
                    } label: {
                        Text("退出 MacWidgetHub")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(20)
        }
    }
}

// MARK: - AppDelegate & Entry

@MainActor
final class HubAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let state = HubAppState()
    private var mainWindow: NSWindow?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()
        state.startAllBackgroundServices()
        setupStatusItem()

        if !CommandLine.arguments.contains("--background") {
            openMainWindow()
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "退出 MacWidgetHub", action: #selector(quitApp), keyEquivalent: "q"))
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(NSMenuItem(title: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowMenu.addItem(NSMenuItem(title: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "square.grid.2x2.fill", accessibilityDescription: "MacWidgetHub")
        }
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "打开主面板", action: #selector(openMainWindow), keyEquivalent: "o"))

        if !state.modules.isEmpty {
            menu.addItem(NSMenuItem.separator())
            for mod in state.modules {
                let modItem = NSMenuItem(title: mod.title, action: #selector(selectModuleFromMenu(_:)), keyEquivalent: "")
                modItem.representedObject = mod.id
                menu.addItem(modItem)
            }
        }

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "通用设置", action: #selector(openSettingsTab), keyEquivalent: ","))
        menu.addItem(NSMenuItem(title: "刷新全部小组件", action: #selector(refreshAllWidgets), keyEquivalent: "r"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(quitApp), keyEquivalent: "q"))
        item.menu = menu
        self.statusItem = item
    }

    @objc private func selectModuleFromMenu(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String {
            state.selectedTab = id
        }
        openMainWindow()
    }

    @objc private func openSettingsTab() {
        state.selectedTab = HubAppState.settingsTabID
        openMainWindow()
    }

    @objc func openMainWindow() {
        if mainWindow == nil {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 720, height: 680),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            win.title = "MacWidgetHub"
            win.center()
            win.isReleasedWhenClosed = false
            win.delegate = self
            win.contentView = NSHostingView(rootView: HubMainView(state: state))
            self.mainWindow = win
        }
        NSApp.setActivationPolicy(.regular)
        mainWindow?.makeKeyAndOrderFront(nil)
        mainWindow?.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async { [weak self] in
            self?.mainWindow?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openMainWindow()
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if mainWindow?.isVisible != true && !CommandLine.arguments.contains("--background") {
            openMainWindow()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let first = urls.first {
            state.selectModule(forURL: first)
        }
        openMainWindow()
    }

    func application(
        _ application: NSApplication,
        continue userActivity: NSUserActivity,
        restorationHandler: @escaping ([any NSUserActivityRestoring]) -> Void
    ) -> Bool {
        state.selectModule(forUserActivity: userActivity)
        openMainWindow()
        return true
    }

    @objc private func refreshAllWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

@main
enum MacWidgetHubMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = HubAppDelegate()
        app.delegate = delegate
        app.run()
    }
}
