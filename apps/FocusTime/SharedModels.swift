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
