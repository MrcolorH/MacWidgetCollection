import AppKit
import Foundation

struct AppUsage: Codable, Identifiable {
    var id: String { bundleId }
    var name: String
    var bundleId: String
    var seconds: Int
}

struct DailyStats: Codable {
    var date: String
    var totalSeconds: Int
    var hourly: [Int]
    var apps: [String: AppUsage]

    init(date: String) {
        self.date = date
        self.totalSeconds = 0
        self.hourly = Array(repeating: 0, count: 24)
        self.apps = [:]
    }
}

struct TrackerConfig: Codable {
    var port: UInt16?
    var idleThresholdSeconds: Double
    var ignoredBundleIds: [String]

    static let `default` = TrackerConfig(
        port: 18999,
        idleThresholdSeconds: 180,
        ignoredBundleIds: [
            "app.wallpapermachine.wallpaper",
            "app.wallpapermachine.wallpaper-extension",
            "com.apple.loginwindow",
            "com.apple.ScreenSaver.Engine",
            "com.apple.UserNotificationCenter"
        ]
    )
}

enum FocusStorage {
    static var realHomeDirectory: URL {
        if let pw = getpwuid(getuid()), let home = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: home), isDirectory: true)
        }
        return URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    }

    static var appSupportDir: URL {
        realHomeDirectory
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("FocusTimeTracker", isDirectory: true)
    }

    static var dataDir: URL {
        appSupportDir.appendingPathComponent("data", isDirectory: true)
    }

    static var iconsDir: URL {
        appSupportDir.appendingPathComponent("icons", isDirectory: true)
    }

    static var configURL: URL {
        appSupportDir.appendingPathComponent("config.json")
    }

    static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        df.locale = Locale(identifier: "en_US_POSIX")
        return df
    }()

    static func ensureDirectories() {
        try? FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: iconsDir, withIntermediateDirectories: true)
    }

    static func iconURL(for bundleId: String) -> URL {
        let safeName = bundleId
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        return iconsDir.appendingPathComponent("\(safeName).png")
    }

    static func saveIcon(_ image: NSImage, for bundleId: String) {
        ensureDirectories()
        let url = iconURL(for: bundleId)
        if FileManager.default.fileExists(atPath: url.path) { return }

        let targetSize = NSSize(width: 64, height: 64)
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(targetSize.width),
            pixelsHigh: Int(targetSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        guard let rep else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: targetSize), from: .zero, operation: .copy, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()

        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url, options: .atomic)
        }
    }

    static func loadCachedIcon(for bundleId: String, size: CGFloat) -> NSImage? {
        let url = iconURL(for: bundleId)
        guard let source = NSImage(contentsOf: url) else { return nil }
        let target = NSImage(size: NSSize(width: size, height: size))
        target.lockFocus()
        source.draw(in: NSRect(x: 0, y: 0, width: size, height: size), from: .zero, operation: .copy, fraction: 1.0)
        target.unlockFocus()
        return target
    }

    static func loadConfig() -> TrackerConfig {
        ensureDirectories()
        if let data = try? Data(contentsOf: configURL),
           let cfg = try? JSONDecoder().decode(TrackerConfig.self, from: data) {
            return cfg
        }
        let cfg = TrackerConfig.default
        saveConfig(cfg)
        return cfg
    }

    static func saveConfig(_ cfg: TrackerConfig) {
        ensureDirectories()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(cfg) {
            try? data.write(to: configURL)
        }
    }

    static func loadStats(for dateString: String) -> DailyStats {
        ensureDirectories()
        let url = dataDir.appendingPathComponent("\(dateString).json")
        if let data = try? Data(contentsOf: url),
           let stats = try? JSONDecoder().decode(DailyStats.self, from: data) {
            return stats
        }
        return DailyStats(date: dateString)
    }

    static func loadTodayStats() -> DailyStats {
        loadStats(for: dateFormatter.string(from: Date()))
    }

    static func saveStats(_ stats: DailyStats) {
        ensureDirectories()
        let url = dataDir.appendingPathComponent("\(stats.date).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(stats) {
            try? data.write(to: url)
        }
    }

    static func loadRecentDays(count: Int = 7) -> [DailyStats] {
        let cal = Calendar.current
        let today = Date()
        return (0..<count).reversed().map { offset in
            let d = cal.date(byAdding: .day, value: -offset, to: today) ?? today
            return loadStats(for: dateFormatter.string(from: d))
        }
    }

    static func formatDuration(_ sec: Int) -> String {
        if sec < 60 { return "\(sec)秒" }
        let h = sec / 3600
        let m = (sec % 3600) / 60
        if h > 0 && m > 0 { return "\(h)小时\(m)分钟" }
        if h > 0 { return "\(h)小时" }
        return "\(m)分钟"
    }

    static func formatShortDuration(_ sec: Int) -> String {
        if sec < 60 { return "\(sec)秒" }
        let h = sec / 3600
        let m = (sec % 3600) / 60
        if h > 0 && m > 0 { return "\(h)小时\(m)分" }
        if h > 0 { return "\(h)小时" }
        return "\(m)分钟"
    }
}
