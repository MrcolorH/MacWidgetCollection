import AppKit

/// 外设按键触发听写设置窗口：支持启用/停用、录制自定义外设按键、一键恢复影石默认键、拦截原按键开关
@MainActor
final class RemoteTriggerSettingsWindowController: NSWindowController {
    private let enableCheckbox = NSButton(checkboxWithTitle: "启用外设单按触发听写", target: nil, action: nil)
    private let swallowCheckbox = NSButton(checkboxWithTitle: "拦截原按键行为（防止按遥控器时误调系统音量）", target: nil, action: nil)
    private let currentKeyLabel = NSTextField(labelWithString: "")
    private let recordButton = NSButton(title: "录制外设按键...", target: nil, action: nil)
    private let resetButton = NSButton(title: "恢复默认（音量+）", target: nil, action: nil)
    private let statusHintLabel = NSTextField(wrappingLabelWithString: "")

    private var isRecording = false

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 240),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "外设触发听写设置"
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)
        setupUI()
        refreshFromService()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showAndFocus() {
        refreshFromService()
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        enableCheckbox.target = self
        enableCheckbox.action = #selector(handleToggleChanged)

        swallowCheckbox.target = self
        swallowCheckbox.action = #selector(handleToggleChanged)

        let keyTitleLabel = NSTextField(labelWithString: "当前绑定按键：")
        keyTitleLabel.font = .systemFont(ofSize: 13, weight: .medium)

        currentKeyLabel.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)
        currentKeyLabel.textColor = .labelColor

        let keyInfoRow = NSStackView(views: [keyTitleLabel, currentKeyLabel])
        keyInfoRow.orientation = .horizontal
        keyInfoRow.alignment = .centerY
        keyInfoRow.spacing = 6

        recordButton.bezelStyle = .rounded
        recordButton.target = self
        recordButton.action = #selector(handleRecordTapped)

        resetButton.bezelStyle = .rounded
        resetButton.target = self
        resetButton.action = #selector(handleResetTapped)

        let buttonRow = NSStackView(views: [recordButton, resetButton])
        buttonRow.orientation = .horizontal
        buttonRow.alignment = .centerY
        buttonRow.spacing = 10

        statusHintLabel.font = .systemFont(ofSize: 12)
        statusHintLabel.textColor = .secondaryLabelColor
        statusHintLabel.stringValue = "触发规则：仅「单次短按」生效，自动过滤双击、三连按与长按（不会误触）。如刚开启辅助功能权限，重启应用后监听即刻生效。"

        let rootStack = NSStackView(views: [
            enableCheckbox,
            swallowCheckbox,
            keyInfoRow,
            buttonRow,
            statusHintLabel
        ])
        rootStack.orientation = .vertical
        rootStack.alignment = .leading
        rootStack.spacing = 14
        rootStack.edgeInsets = NSEdgeInsets(top: 20, left: 22, bottom: 20, right: 22)
        rootStack.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(rootStack)
        NSLayoutConstraint.activate([
            rootStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            rootStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            rootStack.topAnchor.constraint(equalTo: contentView.topAnchor),
            rootStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }

    private func refreshFromService() {
        let settings = RemoteTriggerService.shared.settings
        enableCheckbox.state = settings.isEnabled ? .on : .off
        swallowCheckbox.state = settings.swallowOriginalEvent ? .on : .off
        currentKeyLabel.stringValue = settings.triggerKey.displayName

        let tapStatus = RemoteTriggerService.shared.tapLocationDescription
        statusHintLabel.stringValue = "监听状态：\(tapStatus)\n触发规则：仅「单次短按」生效，自动过滤双击、三连按与长按。"

        if isRecording {
            recordButton.title = "请按下外设按键（点此取消）"
        } else {
            recordButton.title = "录制外设按键..."
        }
    }

    @objc private func handleToggleChanged() {
        var settings = RemoteTriggerService.shared.settings
        settings.isEnabled = (enableCheckbox.state == .on)
        settings.swallowOriginalEvent = (swallowCheckbox.state == .on)
        RemoteTriggerService.shared.updateSettings(settings)
        refreshFromService()
    }

    @objc private func handleRecordTapped() {
        if isRecording {
            isRecording = false
            RemoteTriggerService.shared.cancelRecordingKey()
            refreshFromService()
            return
        }

        isRecording = true
        refreshFromService()
        currentKeyLabel.stringValue = "等待按下外设按键..."

        RemoteTriggerService.shared.startRecordingKey { [weak self] capturedKey in
            guard let self else { return }
            self.isRecording = false
            var settings = RemoteTriggerService.shared.settings
            settings.triggerKey = capturedKey
            RemoteTriggerService.shared.updateSettings(settings)
            self.refreshFromService()
        }
    }

    @objc private func handleResetTapped() {
        isRecording = false
        RemoteTriggerService.shared.cancelRecordingKey()
        var settings = RemoteTriggerService.shared.settings
        settings.triggerKey = .defaultInsta360VolumeUp
        RemoteTriggerService.shared.updateSettings(settings)
        refreshFromService()
    }
}
