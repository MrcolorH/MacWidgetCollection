import Foundation
import CoreGraphics
import ApplicationServices

/// 负责向系统发送底层键盘事件，并管理辅助功能（Accessibility）权限检查
final class KeyEventService: @unchecked Sendable {
    static let shared = KeyEventService()

    /// 标记由 MiniVoiceBar 自身发出的合成按键事件，供外设监听服务识别并忽略
    static let selfEventTag: Int64 = 0x4D564231

    /// 独立的私有事件源，避免与物理键鼠 / Parsec 远程 HID 状态互相阻塞
    private let privateSource = CGEventSource(stateID: .privateState)

    /// 仅用于需要时间间隔的多步动作（如双击左 Ctrl 听写、组合连招）
    private let sequenceQueue = DispatchQueue(label: "com.local.MiniVoiceBar.keySequence", qos: .userInteractive)

    /// 缓存已通过的辅助功能授权状态，避免每次按键都做同步 IPC 查询造成卡顿
    private var isAccessibilityCachedGranted = false

    private init() {
        isAccessibilityCachedGranted = AXIsProcessTrusted()
    }

    /// 检查当前应用是否已获得辅助功能权限
    /// - Parameter prompt: 是否弹出系统授权引导弹窗
    @discardableResult
    func checkAccessibilityPermission(prompt: Bool = false) -> Bool {
        if !prompt && isAccessibilityCachedGranted {
            return true
        }
        let options = ["AXTrustedCheckOptionPrompt" as CFString: prompt as CFBoolean] as CFDictionary
        let granted = AXIsProcessTrustedWithOptions(options)
        if granted {
            isAccessibilityCachedGranted = true
        }
        return granted
    }

    /// 执行按钮对应的键盘动作
    func perform(_ action: KeyStrokeAction) {
        if !checkAccessibilityPermission(prompt: false) {
            _ = checkAccessibilityPermission(prompt: true)
            return
        }

        switch action {
        case let .single(keyCode, flags):
            // 普通单键 / 快捷键直接同步低延迟发送到当前会话，不排队、不 sleep，保证连点跟手不吞字
            postKeyPressImmediate(keyCode: keyCode, flags: flags)

        case let .doubleTapModifier(keyCode, flags):
            sequenceQueue.async {
                // 第一次按下并抬起修饰键
                self.postModifierFlagsChanged(keyCode: keyCode, flags: flags)
                usleep(40_000)
                self.postModifierFlagsChanged(keyCode: keyCode, flags: [])

                // 两次点击间隔 80ms，落在系统双击识别窗口内
                usleep(80_000)

                // 第二次按下并抬起修饰键
                self.postModifierFlagsChanged(keyCode: keyCode, flags: flags)
                usleep(40_000)
                self.postModifierFlagsChanged(keyCode: keyCode, flags: [])
            }

        case let .sequence(steps):
            sequenceQueue.async {
                for step in steps {
                    self.postKeyPressImmediate(keyCode: step.keyCode, flags: step.flags)
                    if step.delayMs > 0 {
                        usleep(step.delayMs * 1000)
                    }
                }
            }
        }
    }

    /// 发送修饰键状态变更事件（macOS 听写等系统级双击修饰键需走 HID 层的 flagsChanged）
    private func postModifierFlagsChanged(keyCode: CGKeyCode, flags: CGEventFlags) {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: !flags.isEmpty) else {
            return
        }

        event.type = .flagsChanged
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: Self.selfEventTag)
        event.post(tap: .cghidEventTap)
    }

    /// 零延迟发送一次完整的按下 + 抬起按键事件（使用 privateState + cgSessionEventTap，不卡顿不粘连）
    private func postKeyPressImmediate(keyCode: CGKeyCode, flags: CGEventFlags) {
        let source = privateSource ?? CGEventSource(stateID: .privateState)
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return
        }

        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.setIntegerValueField(.eventSourceUserData, value: Self.selfEventTag)
        keyUp.setIntegerValueField(.eventSourceUserData, value: Self.selfEventTag)

        keyDown.post(tap: .cgSessionEventTap)
        keyUp.post(tap: .cgSessionEventTap)
    }
}
