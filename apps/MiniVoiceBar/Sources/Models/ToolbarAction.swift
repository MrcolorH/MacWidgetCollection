import Foundation
import CoreGraphics

/// 定义悬浮条按钮触发的底层按键行为，支持单次按键、修饰键双击或组合序列
enum KeyStrokeAction {
    case single(keyCode: CGKeyCode, flags: CGEventFlags = [])
    case doubleTapModifier(keyCode: CGKeyCode, flags: CGEventFlags)
    case sequence([(keyCode: CGKeyCode, flags: CGEventFlags, delayMs: UInt32)])
}

/// 悬浮条按钮数据模型
struct ToolbarAction {
    let id: String
    let title: String
    let symbolName: String
    let keyStroke: KeyStrokeAction
    let isAccent: Bool

    init(
        id: String,
        title: String,
        symbolName: String,
        keyStroke: KeyStrokeAction,
        isAccent: Bool = false
    ) {
        self.id = id
        self.title = title
        self.symbolName = symbolName
        self.keyStroke = keyStroke
        self.isAccent = isAccent
    }
}

/// 预设按钮配置（按最简第一行 + 可展开第二行分组）
enum ToolbarActionRegistry {
    /// 左 Control 设备掩码（NX_DEVICELCTLKEYMASK = 0x00000001）
    private static let leftControlFlags = CGEventFlags(
        rawValue: CGEventFlags.maskControl.rawValue | 0x00000001
    )

    /// 第一行（最简状态常驻按键：听写、回车、退格，右侧再接「数字」与「更多展开」切换键）
    static let primaryActions: [ToolbarAction] = [
        ToolbarAction(
            id: "dictation",
            title: "听写",
            symbolName: "mic.fill",
            keyStroke: .doubleTapModifier(keyCode: 59, flags: leftControlFlags) // 双击左 Ctrl
        ),
        ToolbarAction(
            id: "return",
            title: "回车",
            symbolName: "return",
            keyStroke: .single(keyCode: 36) // Return
        ),
        ToolbarAction(
            id: "backspace",
            title: "退格",
            symbolName: "delete.left.fill",
            keyStroke: .single(keyCode: 51) // Delete / Backspace
        )
    ]

    /// 第二行/折叠区（常用编辑按键：复制、粘贴、全选、撤销）
    static let secondaryActions: [ToolbarAction] = [
        ToolbarAction(
            id: "copy",
            title: "复制",
            symbolName: "doc.on.doc",
            keyStroke: .single(keyCode: 8, flags: .maskCommand) // Cmd + C
        ),
        ToolbarAction(
            id: "paste",
            title: "粘贴",
            symbolName: "doc.on.clipboard",
            keyStroke: .single(keyCode: 9, flags: .maskCommand) // Cmd + V
        ),
        ToolbarAction(
            id: "select_all",
            title: "全选",
            symbolName: "text.badge.checkmark",
            keyStroke: .single(keyCode: 0, flags: .maskCommand) // Cmd + A
        ),
        ToolbarAction(
            id: "undo",
            title: "撤销",
            symbolName: "arrow.uturn.backward",
            keyStroke: .single(keyCode: 6, flags: .maskCommand) // Cmd + Z
        ),
        ToolbarAction(
            id: "close_tab",
            title: "关页面",
            symbolName: "xmark.square",
            keyStroke: .single(keyCode: 13, flags: .maskCommand) // Cmd + W
        ),
        ToolbarAction(
            id: "quit_app",
            title: "退应用",
            symbolName: "power",
            keyStroke: .single(keyCode: 12, flags: .maskCommand) // Cmd + Q
        )
    ]
}
