import AppKit

/// 专为平板远程触控设计的大尺寸圆角按钮（不抢焦点、首次点击即响应、支持长按连发与录音激活态）
@MainActor
final class TouchButton: NSView, InstantTapTarget {
    private let onTap: () -> Void
    private let isAccent: Bool
    private let supportsRepeat: Bool
    private let defaultTitle: String
    private let defaultSymbolName: String

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")

    private var repeatDelayWorkItem: DispatchWorkItem?
    private var repeatTimer: Timer?
    private var globalMouseUpMonitor: Any?

    var isSelected = false {
        didSet { updateAppearance() }
    }

    /// 听写激活态（显示红色录音高亮与「听写中」标签）
    var isRecording = false {
        didSet { updateAppearance() }
    }

    private var isPressed = false {
        didSet { updateAppearance() }
    }

    private var isHovered = false {
        didSet { updateAppearance() }
    }

    init(
        title: String,
        symbolName: String,
        isAccent: Bool = false,
        supportsRepeat: Bool = false,
        width: CGFloat = 86,
        height: CGFloat = 66,
        onTap: @escaping () -> Void
    ) {
        self.onTap = onTap
        self.isAccent = isAccent
        self.supportsRepeat = supportsRepeat
        self.defaultTitle = title
        self.defaultSymbolName = symbolName
        super.init(frame: .zero)
        setupUI(width: width, height: height)
        setupTracking()
    }

    convenience init(action: ToolbarAction, supportsRepeat: Bool = false, onTap: @escaping () -> Void) {
        self.init(
            title: action.title,
            symbolName: action.symbolName,
            isAccent: action.isAccent,
            supportsRepeat: supportsRepeat,
            onTap: onTap
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    private func setupUI(width: CGFloat, height: CGFloat) {
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.masksToBounds = true

        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: width),
            heightAnchor.constraint(equalToConstant: height)
        ])

        iconView.contentTintColor = .white
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.92)
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [iconView, titleLabel])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        updateAppearance()
    }

    private func setupTracking() {
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
    }

    private func updateAppearance() {
        let currentTitle = isRecording ? "听写中" : defaultTitle
        let currentSymbol = isRecording ? "waveform" : defaultSymbolName

        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 21, weight: .semibold)
        iconView.image = NSImage(systemSymbolName: currentSymbol, accessibilityDescription: currentTitle)?
            .withSymbolConfiguration(symbolConfig)
        titleLabel.stringValue = currentTitle

        let highlighted = isAccent || isSelected || isRecording
        let baseColor: NSColor
        if isRecording {
            baseColor = .systemRed
        } else if isAccent || isSelected {
            baseColor = .systemBlue
        } else {
            baseColor = .white
        }

        let alpha: CGFloat
        if isPressed {
            alpha = highlighted ? 0.96 : 0.32
        } else if isHovered {
            alpha = highlighted ? 0.88 : 0.22
        } else {
            alpha = highlighted ? 0.78 : 0.12
        }

        layer?.backgroundColor = baseColor.withAlphaComponent(alpha).cgColor
        layer?.borderWidth = isRecording ? 1.0 : 0.5
        layer?.borderColor = NSColor.white.withAlphaComponent(isRecording ? 0.45 : (highlighted ? 0.28 : 0.14)).cgColor
    }

    private func startAutoRepeat() {
        stopAutoRepeat()

        // 监听全局松手，确保手指滑出按钮范围后松手也能立刻停止连发
        globalMouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            Task { @MainActor in
                self?.stopAutoRepeat()
                self?.isPressed = false
            }
        }

        let delayItem = DispatchWorkItem { [weak self] in
            guard let self, self.isPressed else { return }
            self.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.065, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.isPressed else {
                        self?.stopAutoRepeat()
                        return
                    }
                    self.onTap()
                }
            }
        }
        repeatDelayWorkItem = delayItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: delayItem)
    }

    private func stopAutoRepeat() {
        repeatDelayWorkItem?.cancel()
        repeatDelayWorkItem = nil
        repeatTimer?.invalidate()
        repeatTimer = nil
        if let monitor = globalMouseUpMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseUpMonitor = nil
        }
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        stopAutoRepeat()
        isPressed = false
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        onTap()

        if supportsRepeat {
            startAutoRepeat()
        } else {
            // 非连发按钮兜底自动回弹按压态，防止远程触控丢失 mouseUp 卡住高亮
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
                self?.isPressed = false
            }
        }
    }

    override func mouseUp(with event: NSEvent) {
        stopAutoRepeat()
        isPressed = false
    }
}
