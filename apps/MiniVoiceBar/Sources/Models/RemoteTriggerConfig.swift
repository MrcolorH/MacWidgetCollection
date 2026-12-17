import Foundation
import CoreGraphics

/// 外设触发键类型：支持多媒体/蓝牙快门 HID 按键（如影石遥控器的 volume_increment）及任意普通外设按键
enum RemoteTriggerKey: Codable, Equatable, Sendable {
    /// macOS NX_SYSDEFINED 媒体键（0 = 音量+ / volume_increment，1 = 音量-，7 = 静音，16 = 播放/暂停，17 = 下一曲，18 = 上一曲）
    case mediaKey(nxKeyType: Int32)
    /// 普通键盘 / 宏键盘按键
    case keyboardKey(keyCode: UInt16, modifierFlagsRaw: UInt64)

    /// 影石 Insta360 默认快门键：consumer_key_code = volume_increment（NX_KEYTYPE_SOUND_UP = 0）
    static let defaultInsta360VolumeUp = RemoteTriggerKey.mediaKey(nxKeyType: 0)

    var displayName: String {
        switch self {
        case let .mediaKey(nxKeyType):
            switch nxKeyType {
            case 0: return "音量+（volume_increment / 影石默认）"
            case 1: return "音量-（volume_decrement）"
            case 7: return "静音（mute）"
            case 16: return "播放/暂停（play_or_pause）"
            case 17: return "下一曲（fast_forward / next）"
            case 18: return "上一曲（rewind / previous）"
            default: return "媒体键（NX KeyType \(nxKeyType)）"
            }

        case let .keyboardKey(keyCode, modifierFlagsRaw):
            let flags = CGEventFlags(rawValue: modifierFlagsRaw)
            var parts: [String] = []
            if flags.contains(.maskControl) { parts.append("⌃") }
            if flags.contains(.maskAlternate) { parts.append("⌥") }
            if flags.contains(.maskShift) { parts.append("⇧") }
            if flags.contains(.maskCommand) { parts.append("⌘") }
            parts.append(Self.keyboardKeyName(for: keyCode))
            return parts.joined(separator: " + ")
        }
    }

    private static func keyboardKeyName(for keyCode: UInt16) -> String {
        switch keyCode {
        case 36: return "Return"
        case 48: return "Tab"
        case 49: return "Space"
        case 51: return "Delete"
        case 53: return "Esc"
        case 96: return "F5"
        case 97: return "F6"
        case 98: return "F7"
        case 100: return "F8"
        case 101: return "F9"
        case 109: return "F10"
        case 103: return "F11"
        case 111: return "F12"
        case 122: return "F1"
        case 120: return "F2"
        case 99: return "F3"
        case 118: return "F4"
        default: return "KeyCode(\(keyCode))"
        }
    }
}

/// 可持久化的外设单按触发听写配置
struct RemoteTriggerSettings: Codable, Equatable, Sendable {
    var isEnabled: Bool
    var triggerKey: RemoteTriggerKey
    /// 是否拦截原按键行为（默认开启，防止按影石遥控器时误调系统音量）
    var swallowOriginalEvent: Bool
    /// 连按判定窗口（毫秒）：在此时间内若出现第二次按下，则判定为双击/三击，取消单按触发
    var multiTapWindowMs: Int
    /// 长按判定阈值（毫秒）：按住超过此时长判定为长按，不触发听写
    var longPressThresholdMs: Int

    static let `default` = RemoteTriggerSettings(
        isEnabled: true,
        triggerKey: .defaultInsta360VolumeUp,
        swallowOriginalEvent: true,
        multiTapWindowMs: 350,
        longPressThresholdMs: 450
    )
}

enum RemoteTriggerSettingsStore {
    private static let defaultsKey = "com.local.MiniVoiceBar.remoteTriggerSettings.v1"

    static func load() -> RemoteTriggerSettings {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(RemoteTriggerSettings.self, from: data) else {
            return .default
        }
        return decoded
    }

    static func save(_ settings: RemoteTriggerSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }
}
