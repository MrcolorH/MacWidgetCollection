import AppKit
import SwiftUI
import WidgetKit

struct FocusEntry: TimelineEntry {
    let date: Date
    let stats: DailyStats
    let topApps: [AppUsage]
    let icons: [String: NSImage]
}

struct FocusTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> FocusEntry {
        let sampleApps = [
            AppUsage(name: "Google Chrome", bundleId: "com.google.Chrome", seconds: 3600),
            AppUsage(name: "Antigravity", bundleId: "com.google.antigravity", seconds: 2400),
            AppUsage(name: "微信", bundleId: "com.tencent.xinWeChat", seconds: 1200)
        ]
        var sample = DailyStats(date: FocusStorage.dateFormatter.string(from: Date()))
        sample.totalSeconds = 7200
        sample.hourly[10] = 2400
        sample.hourly[11] = 3200
        sample.hourly[14] = 1600
        return FocusEntry(date: Date(), stats: sample, topApps: sampleApps, icons: loadIcons(for: sampleApps))
    }

    func getSnapshot(in context: Context, completion: @escaping (FocusEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }
        completion(loadCurrentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FocusEntry>) -> Void) {
        let entry = loadCurrentEntry()
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 5, to: Date()) ?? Date().addingTimeInterval(300)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }

    private func loadCurrentEntry() -> FocusEntry {
        let stats = FocusStorage.loadTodayStats()
        let sorted = stats.apps.values.sorted { $0.seconds > $1.seconds }
        return FocusEntry(date: Date(), stats: stats, topApps: sorted, icons: loadIcons(for: sorted))
    }

    private func loadIcons(for apps: [AppUsage]) -> [String: NSImage] {
        var icons: [String: NSImage] = [:]
        for app in apps.prefix(6) {
            if let img = resizedAppIcon(bundleId: app.bundleId, size: 32) {
                icons[app.bundleId] = img
            }
        }
        return icons
    }

    private func resizedAppIcon(bundleId: String, size: CGFloat) -> NSImage? {
        if let cached = FocusStorage.loadCachedIcon(for: bundleId, size: size) {
            return cached
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) else {
            return nil
        }
        let source = NSWorkspace.shared.icon(forFile: url.path)
        let target = NSImage(size: NSSize(width: size, height: size))
        target.lockFocus()
        source.draw(in: NSRect(x: 0, y: 0, width: size, height: size), from: .zero, operation: .copy, fraction: 1.0)
        target.unlockFocus()
        return target
    }
}

struct FocusWidgetView: View {
    @Environment(\.widgetFamily) var family
    var entry: FocusEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
            case .systemLarge:
                largeView
            default:
                mediumView
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "hourglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.blue)
                Text("屏幕时间")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }

            Text(FocusStorage.formatShortDuration(entry.stats.totalSeconds))
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.7)
                .lineLimit(1)

            Spacer(minLength: 2)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(entry.topApps.prefix(2)) { app in
                    HStack(spacing: 5) {
                        appIconView(app.bundleId, size: 13)
                        Text(app.name)
                            .font(.system(size: 11))
                            .lineLimit(1)
                        Spacer()
                        Text(FocusStorage.formatShortDuration(app.seconds))
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var mediumView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color.blue.opacity(0.18))
                        .frame(width: 22, height: 22)
                    Image(systemName: "hourglass")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.blue)
                }

                Text(FocusStorage.formatDuration(entry.stats.totalSeconds))
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .lineLimit(1)

                Spacer()

                Text("今日专注")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .center, spacing: 12) {
                hourlyChart(height: 62)
                    .frame(width: 152)

                VStack(alignment: .leading, spacing: 5) {
                    if entry.topApps.isEmpty {
                        Text("暂无使用记录")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(entry.topApps.prefix(3)) { app in
                            HStack(spacing: 5) {
                                appIconView(app.bundleId, size: 14)
                                Text(app.name)
                                    .font(.system(size: 11, weight: .medium))
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Text(FocusStorage.formatShortDuration(app.seconds))
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var largeView: some View {
        let maxAppSec = max(1, entry.topApps.first?.seconds ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("屏幕时间")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(FocusStorage.formatDuration(entry.stats.totalSeconds))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                }
                Spacer()
                Text(entry.stats.date)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            hourlyChart(height: 76)

            Divider()

            VStack(alignment: .leading, spacing: 7) {
                if entry.topApps.isEmpty {
                    Text("暂无使用记录")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(entry.topApps.prefix(5)) { app in
                        HStack(spacing: 8) {
                            appIconView(app.bundleId, size: 16)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(app.name)
                                        .font(.system(size: 12, weight: .medium))
                                        .lineLimit(1)
                                    Spacer()
                                    Text(FocusStorage.formatDuration(app.seconds))
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.primary.opacity(0.08))
                                        Capsule()
                                            .fill(Color.blue)
                                            .frame(width: max(4, geo.size.width * CGFloat(app.seconds) / CGFloat(maxAppSec)))
                                    }
                                }
                                .frame(height: 4)
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func appIconView(_ bundleId: String, size: CGFloat) -> some View {
        if let img = entry.icons[bundleId] {
            Image(nsImage: img)
                .resizable()
                .frame(width: size, height: size)
                .cornerRadius(3)
        } else {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.secondary.opacity(0.25))
                .frame(width: size, height: size)
        }
    }

    private func hourlyChart(height: CGFloat) -> some View {
        let maxSec = max(3600, entry.stats.hourly.max() ?? 3600)
        return VStack(spacing: 3) {
            ZStack(alignment: .bottomLeading) {
                VStack {
                    Divider()
                    Spacer()
                    Divider()
                    Spacer()
                    Divider()
                }
                .frame(height: height)

                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<24, id: \.self) { hour in
                        let val = entry.stats.hourly[hour]
                        let ratio = min(1.0, CGFloat(val) / CGFloat(maxSec))
                        let barH = val > 0 ? max(4, height * ratio) : 2
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(val > 0 ? Color.blue : Color.primary.opacity(0.12))
                            .frame(maxWidth: .infinity)
                            .frame(height: barH)
                    }
                }
                .frame(height: height, alignment: .bottom)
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
            }
            .font(.system(size: 8.5))
            .foregroundStyle(.secondary)
        }
    }
}

struct FocusTimeWidget: Widget {
    let kind: String = "FocusTimeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FocusTimelineProvider()) { entry in
            FocusWidgetView(entry: entry)
        }
        .configurationDisplayName("屏幕时间")
        .description("实时统计前台应用使用时长，自动忽略桌面壁纸。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct FocusTimeWidgetBundle: WidgetBundle {
    var body: some Widget {
        FocusTimeWidget()
    }
}
