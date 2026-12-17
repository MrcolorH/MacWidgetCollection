import AppKit
import Combine
import Foundation

/// MiniVoiceBar 核心服务协调器：
/// 同时服务于「独立版 StandaloneEntry」与「MacWidgetHub 集成模块」，
/// 负责管理无焦点悬浮面板、远程鼠标光圈、系统听写状态监听及蓝牙外设单按触发服务。
@MainActor
final class MiniVoiceBarManager: ObservableObject {
    static let shared = MiniVoiceBarManager()

    @Published private(set) var isPanelVisible: Bool = false
    @Published var isCursorDotEnabled: Bool = true {
        didSet {
            guard let overlay = cursorDotOverlay, overlay.isEnabled != isCursorDotEnabled else { return }
            overlay.isEnabled = isCursorDotEnabled
        }
    }
    @Published private(set) var isDictationActive: Bool = false
    @Published private(set) var dockEdge: DockEdge = .right
    @Published private(set) var isAccessibilityGranted: Bool = false
    @Published private(set) var remoteSettings: RemoteTriggerSettings = RemoteTriggerService.shared.settings
    @Published private(set) var tapLocationDescription: String = RemoteTriggerService.shared.tapLocationDescription
    @Published private(set) var isRecordingRemoteKey: Bool = false

    private var hasStarted = false
    private var panel: FloatingPanel?
    private var toolbarViewController: ToolbarViewController?
    private var dictationMonitor: DictationStateMonitor?
    private var cursorDotOverlay: CursorDotOverlay?
    private var remoteSettingsWindowController: RemoteTriggerSettingsWindowController?
    private var settingsObserver: NSObjectProtocol?

    private init() {
        isAccessibilityGranted = KeyEventService.shared.checkAccessibilityPermission(prompt: false)
    }

    /// 启动悬浮条与所有后台监听服务（幂等，重复调用安全）
    func start(showPanelOnStart: Bool = true) {
        if hasStarted {
            if showPanelOnStart {
                showPanel()
            }
            return
        }
        hasStarted = true

        // 禁止系统合并快速鼠标事件，减少远程触控连点时的坐标滞后
        NSEvent.isMouseCoalescingEnabled = false

        setupFloatingPanel(showImmediately: showPanelOnStart)
        setupCursorDotOverlay()
        setupDictationMonitor()
        setupRemoteTriggerService()
        observeRemoteSettingsChanges()

        refreshAccessibilityStatus()
    }

    func stop() {
        guard hasStarted else { return }
        hasStarted = false

        if let observer = settingsObserver {
            NotificationCenter.default.removeObserver(observer)
            settingsObserver = nil
        }

        RemoteTriggerService.shared.cancelRecordingKey()
        isRecordingRemoteKey = false
        dictationMonitor?.stop()
        dictationMonitor = nil
        cursorDotOverlay?.stop()
        cursorDotOverlay = nil
        RemoteTriggerService.shared.stop()
        panel?.orderOut(nil)
        panel = nil
        toolbarViewController = nil
        isPanelVisible = false
    }

    // MARK: - 悬浮条与光圈控制

    func showPanel() {
        guard let panel else { return }
        panel.orderFrontRegardless()
        isPanelVisible = true
    }

    func hidePanel() {
        panel?.orderOut(nil)
        isPanelVisible = false
    }

    func togglePanel() {
        if let panel, panel.isVisible {
            hidePanel()
        } else {
            showPanel()
        }
    }

    func resetPanelPosition() {
        guard let panel else { return }
        panel.positionAtRightLowerMiddle()
        panel.orderFrontRegardless()
        dockEdge = panel.dockEdge
        isPanelVisible = true
    }

    func setCursorDotEnabled(_ enabled: Bool) {
        isCursorDotEnabled = enabled
    }

    @discardableResult
    func toggleCursorDot() -> Bool {
        isCursorDotEnabled.toggle()
        return isCursorDotEnabled
    }

    // MARK: - 权限管理

    @discardableResult
    func refreshAccessibilityStatus() -> Bool {
        let granted = KeyEventService.shared.checkAccessibilityPermission(prompt: false)
        isAccessibilityGranted = granted
        return granted
    }

    @discardableResult
    func requestAccessibilityPermission() -> Bool {
        let granted = KeyEventService.shared.checkAccessibilityPermission(prompt: true)
        isAccessibilityGranted = granted
        return granted
    }

    // MARK: - 外设触发设置

    func openRemoteTriggerSettingsWindow() {
        if remoteSettingsWindowController == nil {
            remoteSettingsWindowController = RemoteTriggerSettingsWindowController()
        }
        remoteSettingsWindowController?.showAndFocus()
    }

    func setRemoteTriggerEnabled(_ enabled: Bool) {
        var updated = RemoteTriggerService.shared.settings
        updated.isEnabled = enabled
        RemoteTriggerService.shared.updateSettings(updated)
        syncRemoteTriggerState()
    }

    func setSwallowOriginalEvent(_ swallow: Bool) {
        var updated = RemoteTriggerService.shared.settings
        updated.swallowOriginalEvent = swallow
        RemoteTriggerService.shared.updateSettings(updated)
        syncRemoteTriggerState()
    }

    func toggleRecordRemoteKey() {
        if isRecordingRemoteKey {
            isRecordingRemoteKey = false
            RemoteTriggerService.shared.cancelRecordingKey()
            syncRemoteTriggerState()
            return
        }

        isRecordingRemoteKey = true
        RemoteTriggerService.shared.startRecordingKey { [weak self] capturedKey in
            guard let self else { return }
            self.isRecordingRemoteKey = false
            var updated = RemoteTriggerService.shared.settings
            updated.triggerKey = capturedKey
            RemoteTriggerService.shared.updateSettings(updated)
            self.syncRemoteTriggerState()
        }
    }

    func resetRemoteTriggerToDefault() {
        isRecordingRemoteKey = false
        RemoteTriggerService.shared.cancelRecordingKey()
        var updated = RemoteTriggerService.shared.settings
        updated.triggerKey = .defaultInsta360VolumeUp
        RemoteTriggerService.shared.updateSettings(updated)
        syncRemoteTriggerState()
    }

    // MARK: - 内部初始化

    private func setupFloatingPanel(showImmediately: Bool) {
        let viewController = ToolbarViewController(
            primaryActions: ToolbarActionRegistry.primaryActions,
            secondaryActions: ToolbarActionRegistry.secondaryActions,
            onKeyStroke: { keyStroke in
                KeyEventService.shared.perform(keyStroke)
            },
            onActionTriggered: { [weak self] action in
                if action.id == "backspace" {
                    self?.dictationMonitor?.notifyStateManually(false)
                }
            },
            onHide: { [weak self] in
                self?.hidePanel()
            }
        )

        let panel = FloatingPanel(contentRect: .zero)
        panel.contentViewController = viewController

        viewController.onLayoutChange = { [weak panel] newSize in
            panel?.resizeForCurrentDock(to: newSize, animated: true)
        }

        panel.onDockEdgeChanged = { [weak self, weak viewController] edge in
            viewController?.setDockEdge(edge)
            self?.dockEdge = edge
        }

        // 默认定位在屏幕右侧中下方（单列竖排、不贴底）
        panel.positionAtRightLowerMiddle()
        viewController.view.layoutSubtreeIfNeeded()
        panel.setContentSize(viewController.view.fittingSize)
        panel.positionAtRightLowerMiddle()
        dockEdge = panel.dockEdge

        if showImmediately {
            panel.orderFrontRegardless()
            isPanelVisible = true
        } else {
            isPanelVisible = false
        }

        self.toolbarViewController = viewController
        self.panel = panel
    }

    private func setupCursorDotOverlay() {
        let overlay = CursorDotOverlay()
        overlay.startIfEnabled()
        self.cursorDotOverlay = overlay
        self.isCursorDotEnabled = overlay.isEnabled
    }

    private func setupDictationMonitor() {
        let monitor = DictationStateMonitor { [weak self] isActive in
            self?.isDictationActive = isActive
            self?.toolbarViewController?.setDictationActive(isActive)
        }
        monitor.start()
        self.dictationMonitor = monitor
    }

    private func setupRemoteTriggerService() {
        RemoteTriggerService.shared.onSinglePressTriggered = {
            if let dictationAction = ToolbarActionRegistry.primaryActions.first(where: { $0.id == "dictation" }) {
                KeyEventService.shared.perform(dictationAction.keyStroke)
            }
        }
        RemoteTriggerService.shared.start()
        syncRemoteTriggerState()
    }

    private func observeRemoteSettingsChanges() {
        settingsObserver = NotificationCenter.default.addObserver(
            forName: RemoteTriggerService.settingsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.syncRemoteTriggerState()
            }
        }
    }

    private func syncRemoteTriggerState() {
        remoteSettings = RemoteTriggerService.shared.settings
        tapLocationDescription = RemoteTriggerService.shared.tapLocationDescription
    }
}
