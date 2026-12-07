import AppKit
import Foundation
import SwiftUI
import WidgetKit

// MARK: - App ViewModel & Tracker Engine

final class FocusAppModel: ObservableObject {
    @Published var todayStats: DailyStats
    @Published var weekStats: [DailyStats]
    @Published var config: TrackerConfig
    @Published var currentAppName: String = ""
    @Published var isPaused: Bool = false
    @Published var pauseReason: String? = nil
    @Published var range: ViewRange = .day
    @Published var showIgnoredSheet: Bool = false

    private let tickInterval: Int = 5
    private var isScreenLocked = false
    private var isDisplayAsleep = false
    private var ticksSinceSave: Int = 0
    private var lastWidgetReload = Date.distantPast
    private var iconCache: [String: NSImage] = [:]

    init() {
        self.config = FocusStorage.loadConfig()
        self.todayStats = FocusStorage.loadTodayStats()
        self.weekStats = FocusStorage.loadRecentDays(count: 7)
        for bundleId in todayStats.apps.keys {
            _ = icon(for: bundleId)
        }
    }

    func startTracking() {
        setupNotifications()
        Timer.scheduledTimer(withTimeInterval: TimeInterval(tickInterval), repeats: true) { [weak self] _ in
            self?.tick()
        }
        tick()
    }

    func icon(for bundleId: String) -> NSImage? {
        if let cached = iconCache[bundleId] {
            return cached
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            let img = NSWorkspace.shared.icon(forFile: url.path)
            iconCache[bundleId] = img
            FocusStorage.saveIcon(img, for: bundleId)
            return img
        }
        if let diskCached = FocusStorage.loadCachedIcon(for: bundleId, size: 48) {
            iconCache[bundleId] = diskCached
            return diskCached
        }
        return nil
    }

    func ignoreApp(bundleId: String) {
        if !config.ignoredBundleIds.contains(bundleId) {
            config.ignoredBundleIds.append(bundleId)
            FocusStorage.saveConfig(config)
        }
        if let removed = todayStats.apps.removeValue(forKey: bundleId) {
            todayStats.totalSeconds = max(0, todayStats.totalSeconds - removed.seconds)
            FocusStorage.saveStats(todayStats)
        }
        weekStats = FocusStorage.loadRecentDays(count: 7)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func unignoreApp(bundleId: String) {
        config.ignoredBundleIds.removeAll { $0 == bundleId }
        FocusStorage.saveConfig(config)
    }

    func updateIdleThreshold(_ seconds: Double) {
        config.idleThresholdSeconds = seconds
        FocusStorage.saveConfig(config)
    }

    func reloadAll() {
        todayStats = FocusStorage.loadTodayStats()
        weekStats = FocusStorage.loadRecentDays(count: 7)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func setupNotifications() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isDisplayAsleep = true
            self?.flushSaveAndReload()
        }
        wsCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isDisplayAsleep = false
        }
        wsCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isDisplayAsleep = true
            self?.flushSaveAndReload()
        }
        wsCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isDisplayAsleep = false
        }

        let distCenter = DistributedNotificationCenter.default()
        distCenter.addObserver(forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.isScreenLocked = true
            self?.flushSaveAndReload()
        }
        distCenter.addObserver(forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.isScreenLocked = false
        }
    }

    private func flushSaveAndReload() {
        FocusStorage.saveStats(todayStats)
        weekStats = FocusStorage.loadRecentDays(count: 7)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func tick() {
        let now = Date()
        let today = FocusStorage.dateFormatter.string(from: now)
        if today != todayStats.date {
            FocusStorage.saveStats(todayStats)
            todayStats = FocusStorage.loadStats(for: today)
            weekStats = FocusStorage.loadRecentDays(count: 7)
        }

        if isScreenLocked {
            isPaused = true
            pauseReason = "已锁屏"
            return
        }
        if isDisplayAsleep {
            isPaused = true
            pauseReason = "已熄屏"
            return
        }

        let anyInput = CGEventType(rawValue: UInt32.max)!
        let idleSeconds = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        if idleSeconds > config.idleThresholdSeconds {
            isPaused = true
            pauseReason = "无操作暂停"
            return
        }

        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              let bundleId = frontApp.bundleIdentifier else {
            isPaused = true
            pauseReason = "无前台应用"
            return
        }

        if config.ignoredBundleIds.contains(bundleId) {
            isPaused = true
            pauseReason = "已忽略 (\(frontApp.localizedName ?? bundleId))"
            return
        }

        let appName = frontApp.localizedName ?? bundleId
        currentAppName = appName
        isPaused = false
        pauseReason = nil

        if let appIcon = frontApp.icon {
            if iconCache[bundleId] == nil {
                iconCache[bundleId] = appIcon
            }
            FocusStorage.saveIcon(appIcon, for: bundleId)
        }

        let hour = Calendar.current.component(.hour, from: now)
        todayStats.totalSeconds += tickInterval
        if hour >= 0 && hour < 24 {
            todayStats.hourly[hour] += tickInterval
        }

        if var existing = todayStats.apps[bundleId] {
            existing.seconds += tickInterval
            existing.name = appName
            todayStats.apps[bundleId] = existing
        } else {
            todayStats.apps[bundleId] = AppUsage(name: appName, bundleId: bundleId, seconds: tickInterval)
        }

        if let idx = weekStats.indices.last {
            weekStats[idx] = todayStats
        }

        ticksSinceSave += 1
        if ticksSinceSave >= 6 {
            ticksSinceSave = 0
            FocusStorage.saveStats(todayStats)
            if now.timeIntervalSince(lastWidgetReload) >= 60 {
                lastWidgetReload = now
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }
}

// MARK: - macOS System Settings Style UI

enum ViewRange: String, CaseIterable {
    case day = "日"
    case week = "周"
}

struct ScreenTimeMainView: View {
    @ObservedObject var model: FocusAppModel

    private var displayedTotalSeconds: Int {
        switch model.range {
        case .day:
            return model.todayStats.totalSeconds
        case .week:
            return model.weekStats.reduce(0) { $0 + $1.totalSeconds }
        }
    }

    private var displayedApps: [AppUsage] {
        switch model.range {
        case .day:
            return model.todayStats.apps.values.sorted { $0.seconds > $1.seconds }
        case .week:
            var merged: [String: AppUsage] = [:]
            for day in model.weekStats {
                for (bid, usage) in day.apps {
                    if var cur = merged[bid] {
                        cur.seconds += usage.seconds
                        merged[bid] = cur
                    } else {
                        merged[bid] = usage
                    }
                }
            }
            return merged.values.sorted { $0.seconds > $1.seconds }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Header segmented picker
                HStack {
                    Picker("", selection: $model.range) {
                        ForEach(ViewRange.allCases, id: \.self) { r in
                            Text(r.rawValue).tag(r)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 240)

                    Spacer()

                    HStack(spacing: 6) {
                        Circle()
                            .fill(model.isPaused ? Color.orange : Color.green)
                            .frame(width: 7, height: 7)
                        Text(model.isPaused ? (model.pauseReason ?? "已暂停") : "正在记录: \(model.currentAppName)")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.primary.opacity(0.05))
                    .clipShape(Capsule())
                }

                // Card 1: Screen Time Chart Card
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(model.range == .day ? "今天 (\(shortDate(model.todayStats.date)))" : "近 7 天总计")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                            Text(FocusStorage.formatDuration(displayedTotalSeconds))
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                        }
                        Spacer()
                        if model.range == .week {
                            let activeDays = max(1, model.weekStats.filter { $0.totalSeconds > 0 }.count)
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("日均")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                Text(FocusStorage.formatDuration(displayedTotalSeconds / activeDays))
                                    .font(.system(size: 14, weight: .semibold))
                            }
                        }
                    }

                    if model.range == .day {
                        dayHourlyChart
                    } else {
                        weekDailyChart
                    }
                }
                .padding(18)
                .background(Color(nsColor: .controlBackgroundColor))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )

                // Card 2: Most Used Apps
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("最常使用")
                            .font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Text("悬停或点击右侧按钮可屏蔽")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    if displayedApps.isEmpty {
                        HStack {
                            Spacer()
                            Text("暂无使用记录，切换到其他软件使用几秒即可看到统计")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 24)
                            Spacer()
                        }
                    } else {
                        let maxSec = max(1, displayedApps.first?.seconds ?? 1)
                        VStack(spacing: 0) {
                            ForEach(Array(displayedApps.prefix(15).enumerated()), id: \.element.id) { index, app in
                                HStack(spacing: 12) {
                                    if let img = model.icon(for: app.bundleId) {
                                        Image(nsImage: img)
                                            .resizable()
                                            .frame(width: 24, height: 24)
                                            .cornerRadius(5)
                                    } else {
                                        RoundedRectangle(cornerRadius: 5)
                                            .fill(Color.secondary.opacity(0.2))
                                            .frame(width: 24, height: 24)
                                    }

                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(app.name)
                                                .font(.system(size: 13, weight: .medium))
                                            Spacer()
                                            Text(FocusStorage.formatDuration(app.seconds))
                                                .font(.system(size: 12))
                                                .foregroundStyle(.secondary)
                                        }

                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                Capsule().fill(Color.primary.opacity(0.07))
                                                Capsule()
                                                    .fill(Color.accentColor)
                                                    .frame(width: max(4, geo.size.width * CGFloat(app.seconds) / CGFloat(maxSec)))
                                            }
                                        }
                                        .frame(height: 5)
                                    }

                                    Button("忽略") {
                                        model.ignoreApp(bundleId: app.bundleId)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                                .padding(.vertical, 8)

                                if index < min(14, displayedApps.count - 1) {
                                    Divider()
                                }
                            }
                        }
                    }
                }
                .padding(18)
                .background(Color(nsColor: .controlBackgroundColor))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )

                // Card 3: Settings & Ignored List
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("统计设置与忽略名单")
                            .font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Button("刷新桌面小组件") {
                            model.reloadAll()
                        }
                        .controlSize(.small)
                    }

                    HStack {
                        Text("无键鼠操作自动暂停")
                            .font(.system(size: 13))
                        Spacer()
                        Picker("", selection: Binding(
                            get: { Int(model.config.idleThresholdSeconds) },
                            set: { model.updateIdleThreshold(Double($0)) }
                        )) {
                            Text("1 分钟").tag(60)
                            Text("3 分钟").tag(180)
                            Text("5 分钟").tag(300)
                            Text("10 分钟").tag(600)
                        }
                        .frame(width: 120)
                    }

                    Divider()

                    HStack {
                        Text("已忽略的进程（\(model.config.ignoredBundleIds.count) 个）")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(model.showIgnoredSheet ? "收起" : "管理") {
                            model.showIgnoredSheet.toggle()
                        }
                        .controlSize(.small)
                    }

                    if model.showIgnoredSheet {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(model.config.ignoredBundleIds, id: \.self) { bid in
                                HStack {
                                    Text(bid)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Button("移除") {
                                        model.unignoreApp(bundleId: bid)
                                    }
                                    .buttonStyle(.borderless)
                                    .font(.system(size: 11.5))
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(18)
                .background(Color(nsColor: .controlBackgroundColor))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }
            .padding(22)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 560, minHeight: 620)
    }

    private var dayHourlyChart: some View {
        let maxSec = max(3600, model.todayStats.hourly.max() ?? 3600)
        return VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 10) {
                ZStack(alignment: .bottomLeading) {
                    VStack {
                        Divider()
                        Spacer()
                        Divider()
                        Spacer()
                        Divider()
                    }
                    .frame(height: 110)

                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(0..<24, id: \.self) { hour in
                            let val = model.todayStats.hourly[hour]
                            let ratio = min(1.0, CGFloat(val) / CGFloat(maxSec))
                            let barH = val > 0 ? max(5, 110 * ratio) : 3
                            RoundedRectangle(cornerRadius: 3)
                                .fill(val > 0 ? Color.accentColor : Color.primary.opacity(0.1))
                                .frame(maxWidth: .infinity)
                                .frame(height: barH)
                                .help("\(hour)时: \(FocusStorage.formatDuration(val))")
                        }
                    }
                    .frame(height: 110, alignment: .bottom)
                }

                VStack(alignment: .leading) {
                    Text("1小时")
                    Spacer()
                    Text("30分钟")
                    Spacer()
                    Text("0秒")
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .frame(width: 42, height: 110)
            }

            HStack {
                Text("0时")
                Spacer()
                Text("6时")
                Spacer()
                Text("12时")
                Spacer()
                Text("18时")
                Spacer()
                Text("")
                    .frame(width: 42)
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
        }
    }

    private var weekDailyChart: some View {
        let maxSec = max(3600, model.weekStats.map { $0.totalSeconds }.max() ?? 3600)
        return VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 12) {
                ZStack(alignment: .bottomLeading) {
                    VStack {
                        Divider()
                        Spacer()
                        Divider()
                        Spacer()
                        Divider()
                    }
                    .frame(height: 110)

                    HStack(alignment: .bottom, spacing: 14) {
                        ForEach(model.weekStats, id: \.date) { day in
                            let ratio = min(1.0, CGFloat(day.totalSeconds) / CGFloat(maxSec))
                            let barH = day.totalSeconds > 0 ? max(6, 110 * ratio) : 3
                            VStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(day.date == model.todayStats.date ? Color.accentColor : Color.accentColor.opacity(0.55))
                                    .frame(maxWidth: 28)
                                    .frame(height: barH)
                                    .help("\(day.date): \(FocusStorage.formatDuration(day.totalSeconds))")
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 110, alignment: .bottom)
                }

                VStack(alignment: .leading) {
                    Text(FocusStorage.formatShortDuration(maxSec))
                    Spacer()
                    Text(FocusStorage.formatShortDuration(maxSec / 2))
                    Spacer()
                    Text("0秒")
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .frame(width: 48, height: 110)
            }

            HStack(spacing: 14) {
                ForEach(model.weekStats, id: \.date) { day in
                    Text(weekdayLabel(day.date))
                        .frame(maxWidth: .infinity)
                }
                Text("").frame(width: 48)
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
        }
    }

    private func shortDate(_ dateStr: String) -> String {
        let parts = dateStr.split(separator: "-")
        if parts.count == 3, let m = Int(parts[1]), let d = Int(parts[2]) {
            return "\(m)月\(d)日"
        }
        return dateStr
    }

    private func weekdayLabel(_ dateStr: String) -> String {
        guard let date = FocusStorage.dateFormatter.date(from: dateStr) else { return dateStr }
        let cal = Calendar.current
        let w = cal.component(.weekday, from: date)
        let names = ["", "日", "一", "二", "三", "四", "五", "六"]
        return names[w]
    }
}

// MARK: - App Delegate (Menu Bar + Window Lifecycle)

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = FocusAppModel()
    var statusItem: NSStatusItem?
    var mainWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()
        model.startTracking()
        setupStatusItem()
        if !CommandLine.arguments.contains("--background") {
            openMainWindow()
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "退出 屏幕时间", action: #selector(quitApp), keyEquivalent: "q"))
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "窗口")
        fileMenu.addItem(NSMenuItem(title: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        fileMenu.addItem(NSMenuItem(title: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        NSApp.mainMenu = mainMenu
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openMainWindow()
        return true
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "hourglass", accessibilityDescription: "屏幕时间")
        }
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "打开屏幕时间面板", action: #selector(openMainWindow), keyEquivalent: "o"))
        menu.addItem(NSMenuItem(title: "刷新桌面小组件", action: #selector(refreshWidgets), keyEquivalent: "r"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(quitApp), keyEquivalent: "q"))
        item.menu = menu
        self.statusItem = item
    }

    @objc func openMainWindow() {
        if mainWindow == nil {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 620, height: 700),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            win.title = "屏幕时间"
            win.center()
            win.isReleasedWhenClosed = false
            win.delegate = self
            win.contentView = NSHostingView(rootView: ScreenTimeMainView(model: model))
            self.mainWindow = win
        }
        NSApp.setActivationPolicy(.regular)
        mainWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    @objc func refreshWidgets() {
        model.reloadAll()
    }

    @objc func quitApp() {
        FocusStorage.saveStats(model.todayStats)
        NSApp.terminate(nil)
    }
}

@main
enum FocusTimeMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
