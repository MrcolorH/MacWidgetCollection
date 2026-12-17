import AppKit

/// 独立打包专用入口：顶部菜单栏常驻托管（无 Dock 图标）
/// - 左键点击顶部图标：直接显示 / 隐藏悬浮窗
/// - 右键点击顶部图标：弹出快捷菜单（显示/隐藏、重置位置、远程光圈、外设按键设置、检查权限、退出应用）
@MainActor
final class StandaloneAppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var cursorDotMenuItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 顶部菜单栏托管模式：不在 Dock 栏显示常驻图标，也不抢占前台焦点
        NSApp.setActivationPolicy(.accessory)
        MiniVoiceBarManager.shared.start(showPanelOnStart: true)
        setupStatusBarItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        MiniVoiceBarManager.shared.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MiniVoiceBarManager.shared.showPanel()
        return true
    }

    private func setupStatusBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "mic.circle.fill", accessibilityDescription: "MiniVoiceBar")
            button.toolTip = "左键：显示/隐藏悬浮条｜右键：更多选项与退出"
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "显示 / 隐藏悬浮条", action: #selector(togglePanel), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "重置悬浮条位置", action: #selector(resetPanelPosition), keyEquivalent: ""))

        let cursorItem = NSMenuItem(title: "显示远程鼠标光圈", action: #selector(toggleCursorDot), keyEquivalent: "")
        cursorItem.state = MiniVoiceBarManager.shared.isCursorDotEnabled ? .on : .off
        self.cursorDotMenuItem = cursorItem
        menu.addItem(cursorItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "外设触发听写设置...", action: #selector(openRemoteTriggerSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem(title: "检查辅助功能权限", action: #selector(checkPermission), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "退出 MiniVoiceBar", action: #selector(quitApp), keyEquivalent: "q"))

        self.statusMenu = menu
        self.statusItem = item
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePanel()
            return
        }

        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            cursorDotMenuItem?.state = MiniVoiceBarManager.shared.isCursorDotEnabled ? .on : .off
            if let menu = statusMenu, let item = statusItem {
                item.menu = menu
                item.button?.performClick(nil)
                item.menu = nil
            }
        } else {
            togglePanel()
        }
    }

    @objc private func togglePanel() {
        MiniVoiceBarManager.shared.togglePanel()
    }

    @objc private func resetPanelPosition() {
        MiniVoiceBarManager.shared.resetPanelPosition()
    }

    @objc private func toggleCursorDot() {
        let enabled = MiniVoiceBarManager.shared.toggleCursorDot()
        cursorDotMenuItem?.state = enabled ? .on : .off
    }

    @objc private func openRemoteTriggerSettings() {
        MiniVoiceBarManager.shared.openRemoteTriggerSettingsWindow()
    }

    @objc private func checkPermission() {
        let granted = MiniVoiceBarManager.shared.requestAccessibilityPermission()
        if granted {
            let alert = NSAlert()
            alert.messageText = "辅助功能权限已开启"
            alert.informativeText = "MiniVoiceBar 已具备模拟按键与外设监听权限，可直接配合系统听写和远程触控使用。"
            alert.runModal()
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

@main
enum MiniVoiceBarMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = StandaloneAppDelegate()
        app.delegate = delegate
        app.run()
    }
}
