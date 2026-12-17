import Foundation
import AppKit
import CoreGraphics

/// 外设按键监听与「严格单次短按」状态机服务：
/// - 支持拦截并识别任意自定义外设按键（默认绑定影石遥控器 volume_increment）
/// - 严格区分单次短按与双击 / 三连按 / 长按：只有干净的单次短按才会触发听写，
///   双击、三击、长按均会被彻底过滤，绝不误触发。
@MainActor
final class RemoteTriggerService {
    static let shared = RemoteTriggerService()
    static let settingsDidChangeNotification = Notification.Name("MiniVoiceBar.RemoteTriggerSettingsDidChange")

    private(set) var settings: RemoteTriggerSettings = RemoteTriggerSettingsStore.load()
    var onSinglePressTriggered: (() -> Void)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    /// 录制模式：开启后捕获下一次按下的外设按键并回调给设置窗口
    private var isRecordingKey = false
    private var onKeyRecorded: ((RemoteTriggerKey) -> Void)?

    // MARK: - 严格单次短按状态机变量
    private var isKeyCurrentlyDown = false
    private var currentKeyDownTime: TimeInterval = 0
    private var currentPressIsLong = false
    private var tapCountInWindow = 0
    private var pendingSingleTapWorkItem: DispatchWorkItem?
    private var sequenceResetWorkItem: DispatchWorkItem?

    private init() {}

    func start() {
        stop()
        setupEventTap()
    }

    func stop() {
        resetGestureState()
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            eventTap = nil
        }
    }

    func updateSettings(_ newSettings: RemoteTriggerSettings) {
        settings = newSettings
        RemoteTriggerSettingsStore.save(newSettings)
        resetGestureState()

        if eventTap == nil {
            setupEventTap()
        }
        NotificationCenter.default.post(name: Self.settingsDidChangeNotification, object: nil)
    }

    /// 进入按键录制模式，等待用户按下任意外设或键盘按键
    func startRecordingKey(onCaptured: @escaping (RemoteTriggerKey) -> Void) {
        if eventTap == nil {
            setupEventTap()
        }
        resetGestureState()
        isRecordingKey = true
        onKeyRecorded = onCaptured
    }

    func cancelRecordingKey() {
        isRecordingKey = false
        onKeyRecorded = nil
    }

    private(set) var tapLocationDescription: String = "未启动"

    var isTapActive: Bool {
        eventTap != nil
    }

    private func setupEventTap() {
        // 同时监听 NX_SYSDEFINED (14, 媒体/蓝牙快门键) 与普通 keyDown / keyUp
        let sysDefinedMask: CGEventMask = 1 << 14
        let keyDownMask: CGEventMask = 1 << CGEventType.keyDown.rawValue
        let keyUpMask: CGEventMask = 1 << CGEventType.keyUp.rawValue
        let eventMask = sysDefinedMask | keyDownMask | keyUpMask

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { proxy, type, cgEvent, refcon in
            guard let refcon else { return Unmanaged.passUnretained(cgEvent) }
            let service = Unmanaged<RemoteTriggerService>.fromOpaque(refcon).takeUnretainedValue()
            return service.handleTapCallback(proxy: proxy, type: type, cgEvent: cgEvent)
        }

        // 优先挂载在 cghidEventTap（macOS 媒体/蓝牙快门键 NX_SYSDEFINED 需在 HID 层拦截，避免被系统音量提前吞掉）
        let tap: CFMachPort?
        if let hidTap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: callback,
            userInfo: userInfo
        ) {
            tap = hidTap
            tapLocationDescription = "运行中（HID 层）"
        } else if let sessionTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: callback,
            userInfo: userInfo
        ) {
            tap = sessionTap
            tapLocationDescription = "运行中（Session 层）"
        } else {
            tap = nil
            tapLocationDescription = "未启动（请检查「辅助功能」与「输入监控」权限）"
        }

        guard let activeTap = tap else {
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, activeTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: activeTap, enable: true)

        self.eventTap = activeTap
        self.runLoopSource = source
    }

    /// CGEventTap 回调（运行在主 RunLoop 上）
    private nonisolated func handleTapCallback(
        proxy: CGEventTapProxy,
        type: CGEventType,
        cgEvent: CGEvent
    ) -> Unmanaged<CGEvent>? {
        return MainActor.assumeIsolated {
            // 系统超时或用户输入导致 tap 暂停时自动恢复
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = self.eventTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                return Unmanaged.passUnretained(cgEvent)
            }

            // 忽略 MiniVoiceBar 自己模拟发出的按键事件，防止循环触发
            if cgEvent.getIntegerValueField(.eventSourceUserData) == KeyEventService.selfEventTag {
                return Unmanaged.passUnretained(cgEvent)
            }

            guard let parsed = parseEvent(type: type, cgEvent: cgEvent) else {
                return Unmanaged.passUnretained(cgEvent)
            }

            // 1. 若处于设置页面的「录制外设按键」模式：捕获按下事件并吞掉原按键
            if isRecordingKey {
                if parsed.isDown && !parsed.isRepeat {
                    isRecordingKey = false
                    let callback = onKeyRecorded
                    onKeyRecorded = nil
                    callback?(parsed.key)
                }
                return nil
            }

            // 2. 正常监听模式：未启用或不匹配已配置的触发键则原样放行
            guard settings.isEnabled, parsed.key == settings.triggerKey else {
                return Unmanaged.passUnretained(cgEvent)
            }

            // 3. 送入「严格单次短按」状态机（自动过滤双击、三击、长按）
            processTriggerEvent(isDown: parsed.isDown, isRepeat: parsed.isRepeat)

            // 4. 根据配置决定是否拦截原按键事件（如阻止音量+调整系统音量）
            return settings.swallowOriginalEvent ? nil : Unmanaged.passUnretained(cgEvent)
        }
    }

    private struct ParsedKeyEvent {
        let key: RemoteTriggerKey
        let isDown: Bool
        let isRepeat: Bool
    }

    /// 解析系统媒体键（NX_SYSDEFINED）或普通键盘事件
    private func parseEvent(type: CGEventType, cgEvent: CGEvent) -> ParsedKeyEvent? {
        if type.rawValue == 14 {
            // NX_SYSDEFINED -> 通过 NSEvent 解析 aux control media key
            guard let nsEvent = NSEvent(cgEvent: cgEvent),
                  nsEvent.subtype.rawValue == 8 else {
                return nil
            }
            let data1 = nsEvent.data1
            let nxKeyType = Int32((data1 & 0xFFFF0000) >> 16)
            let keyFlags = data1 & 0x0000FFFF
            let keyState = (keyFlags & 0xFF00) >> 8
            let isRepeat = (keyFlags & 0x01) != 0

            // 0x0A = keyDown, 0x0B = keyUp
            guard keyState == 0x0A || keyState == 0x0B else { return nil }
            return ParsedKeyEvent(
                key: .mediaKey(nxKeyType: nxKeyType),
                isDown: keyState == 0x0A,
                isRepeat: isRepeat
            )
        }

        if type == .keyDown || type == .keyUp {
            let keyCode = UInt16(cgEvent.getIntegerValueField(.keyboardEventKeycode))
            let relevantMask: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
            let filteredFlags = cgEvent.flags.intersection(relevantMask)
            let isRepeat = cgEvent.getIntegerValueField(.keyboardEventAutorepeat) != 0
            return ParsedKeyEvent(
                key: .keyboardKey(keyCode: keyCode, modifierFlagsRaw: filteredFlags.rawValue),
                isDown: type == .keyDown,
                isRepeat: isRepeat
            )
        }

        return nil
    }

    /// 严格单次短按状态机：
    /// - 任何长按（repeat 标志或按住时长 >= longPressThresholdMs）直接丢弃
    /// - 任何连按（multiTapWindowMs 内出现第 2、3... 次按下）立刻取消待触发的单按，直到整组连按结束并冷却
    private func processTriggerEvent(isDown: Bool, isRepeat: Bool) {
        let now = CFAbsoluteTimeGetCurrent()
        let multiTapDelay = Double(settings.multiTapWindowMs) / 1000.0
        let longPressThreshold = Double(settings.longPressThresholdMs) / 1000.0

        if isDown {
            // 取消之前的冷却重置任务
            sequenceResetWorkItem?.cancel()
            sequenceResetWorkItem = nil

            // 系统自动连发 repeat -> 明确是长按，立即废除本次及后续触发
            if isRepeat {
                currentPressIsLong = true
                pendingSingleTapWorkItem?.cancel()
                pendingSingleTapWorkItem = nil
                return
            }

            // 如果在单按等待窗口内迎来了第 2 次 / 第 3 次按下 -> 立刻取消单按触发！
            pendingSingleTapWorkItem?.cancel()
            pendingSingleTapWorkItem = nil

            isKeyCurrentlyDown = true
            currentKeyDownTime = now
            currentPressIsLong = false
            tapCountInWindow += 1
        } else {
            // keyUp：计算按住时长
            let holdDuration = isKeyCurrentlyDown ? (now - currentKeyDownTime) : 0
            isKeyCurrentlyDown = false

            if currentPressIsLong || holdDuration >= longPressThreshold {
                // 长按结束：绝不触发，等待短暂冷却后清零计数
                scheduleSequenceReset(after: multiTapDelay + 0.08)
                return
            }

            if tapCountInWindow == 1 {
                // 第 1 次短按完成：等待 multiTapWindowMs，确认后面没有第 2/3 次连按后才真正触发听写
                let workItem = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    let shouldTrigger = (self.tapCountInWindow == 1) && !self.isKeyCurrentlyDown && !self.currentPressIsLong
                    self.tapCountInWindow = 0
                    self.pendingSingleTapWorkItem = nil
                    if shouldTrigger {
                        self.onSinglePressTriggered?()
                    }
                }
                pendingSingleTapWorkItem = workItem
                DispatchQueue.main.asyncAfter(deadline: .now() + multiTapDelay, execute: workItem)
            } else {
                // 双击、三击或更多次连按：完全忽略，等整段连按停下后再清零状态
                pendingSingleTapWorkItem?.cancel()
                pendingSingleTapWorkItem = nil
                scheduleSequenceReset(after: multiTapDelay + 0.08)
            }
        }
    }

    private func scheduleSequenceReset(after delay: TimeInterval) {
        sequenceResetWorkItem?.cancel()
        let resetItem = DispatchWorkItem { [weak self] in
            self?.resetGestureState()
        }
        sequenceResetWorkItem = resetItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: resetItem)
    }

    private func resetGestureState() {
        isKeyCurrentlyDown = false
        currentPressIsLong = false
        tapCountInWindow = 0
        pendingSingleTapWorkItem?.cancel()
        pendingSingleTapWorkItem = nil
        sequenceResetWorkItem?.cancel()
        sequenceResetWorkItem = nil
    }
}
