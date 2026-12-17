import AppKit
import CoreGraphics

/// 可展开的虚拟数字键盘（0-9 + 长按可连发退格 + 回车），适合输入密码与数字验证码
@MainActor
final class NumericKeypadView: NSView {
    private struct KeySpec {
        let label: String
        let symbolName: String?
        let action: KeyStrokeAction
        let isAccent: Bool
        let supportsRepeat: Bool

        init(
            label: String,
            symbolName: String? = nil,
            keyCode: CGKeyCode,
            isAccent: Bool = false,
            supportsRepeat: Bool = false
        ) {
            self.label = label
            self.symbolName = symbolName
            self.action = .single(keyCode: keyCode)
            self.isAccent = isAccent
            self.supportsRepeat = supportsRepeat
        }
    }

    private let onKeyTap: (KeyStrokeAction) -> Void

    /// 使用主键盘数字区虚拟键码（兼容密码框与所有系统输入场景）
    private static let keyRows: [[KeySpec]] = [
        [
            KeySpec(label: "1", keyCode: 18),
            KeySpec(label: "2", keyCode: 19),
            KeySpec(label: "3", keyCode: 20)
        ],
        [
            KeySpec(label: "4", keyCode: 21),
            KeySpec(label: "5", keyCode: 23),
            KeySpec(label: "6", keyCode: 22)
        ],
        [
            KeySpec(label: "7", keyCode: 26),
            KeySpec(label: "8", keyCode: 28),
            KeySpec(label: "9", keyCode: 25)
        ],
        [
            KeySpec(label: "退格", symbolName: "delete.left.fill", keyCode: 51, supportsRepeat: true),
            KeySpec(label: "0", keyCode: 29),
            KeySpec(label: "回车", symbolName: "return", keyCode: 36)
        ]
    ]

    init(onKeyTap: @escaping (KeyStrokeAction) -> Void) {
        self.onKeyTap = onKeyTap
        super.init(frame: .zero)
        setupLayout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { false }

    private func setupLayout() {
        translatesAutoresizingMaskIntoConstraints = false

        let rowsStack = NSStackView()
        rowsStack.orientation = .vertical
        rowsStack.alignment = .centerX
        rowsStack.spacing = 8
        rowsStack.translatesAutoresizingMaskIntoConstraints = false

        for row in Self.keyRows {
            let rowStack = NSStackView()
            rowStack.orientation = .horizontal
            rowStack.alignment = .centerY
            rowStack.spacing = 8

            for spec in row {
                let button = KeypadKeyButton(
                    label: spec.label,
                    symbolName: spec.symbolName,
                    isAccent: spec.isAccent,
                    supportsRepeat: spec.supportsRepeat
                ) { [weak self] in
                    self?.onKeyTap(spec.action)
                }
                rowStack.addArrangedSubview(button)
            }
            rowsStack.addArrangedSubview(rowStack)
        }

        addSubview(rowsStack)
        NSLayoutConstraint.activate([
            rowsStack.topAnchor.constraint(equalTo: topAnchor),
            rowsStack.bottomAnchor.constraint(equalTo: bottomAnchor),
            rowsStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            rowsStack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }
}

/// 数字键盘单键组件（大尺寸圆角触控按钮，不抢焦点，退格支持长按连发）
@MainActor
private final class KeypadKeyButton: NSView, InstantTapTarget {
    private let onTap: () -> Void
    private let isAccent: Bool
    private let supportsRepeat: Bool

    private var repeatDelayWorkItem: DispatchWorkItem?
    private var repeatTimer: Timer?
    private var globalMouseUpMonitor: Any?

    private var isPressed = false {
        didSet { updateAppearance() }
    }

    private var isHovered = false {
        didSet { updateAppearance() }
    }

    init(
        label: String,
        symbolName: String?,
        isAccent: Bool,
        supportsRepeat: Bool,
        onTap: @escaping () -> Void
    ) {
        self.onTap = onTap
        self.isAccent = isAccent
        self.supportsRepeat = supportsRepeat
        super.init(frame: .zero)
        setupUI(label: label, symbolName: symbolName)
        setupTracking()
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

    private func setupUI(label: String, symbolName: String?) {
        wantsLayer = true
        layer?.cornerRadius = 11
        layer?.masksToBounds = true

        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 120),
            heightAnchor.constraint(equalToConstant: 48)
        ])

        if let symbolName {
            let iconView = NSImageView()
            let config = NSImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
            iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: label)?
                .withSymbolConfiguration(config)
            iconView.contentTintColor = .white

            let textLabel = NSTextField(labelWithString: label)
            textLabel.font = .systemFont(ofSize: 13, weight: .medium)
            textLabel.textColor = NSColor.white.withAlphaComponent(0.92)

            let stack = NSStackView(views: [iconView, textLabel])
            stack.orientation = .horizontal
            stack.alignment = .centerY
            stack.spacing = 6
            stack.translatesAutoresizingMaskIntoConstraints = false

            addSubview(stack)
            NSLayoutConstraint.activate([
                stack.centerXAnchor.constraint(equalTo: centerXAnchor),
                stack.centerYAnchor.constraint(equalTo: centerYAnchor)
            ])
        } else {
            let digitLabel = NSTextField(labelWithString: label)
            digitLabel.font = .monospacedDigitSystemFont(ofSize: 22, weight: .medium)
            digitLabel.textColor = .white
            digitLabel.alignment = .center
            digitLabel.translatesAutoresizingMaskIntoConstraints = false

            addSubview(digitLabel)
            NSLayoutConstraint.activate([
                digitLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
                digitLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
            ])
        }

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
        let baseColor: NSColor = isAccent ? .systemBlue : .white
        let alpha: CGFloat
        if isPressed {
            alpha = isAccent ? 0.95 : 0.32
        } else if isHovered {
            alpha = isAccent ? 0.85 : 0.22
        } else {
            alpha = isAccent ? 0.68 : 0.14
        }

        layer?.backgroundColor = baseColor.withAlphaComponent(alpha).cgColor
        layer?.borderWidth = 0.5
        layer?.borderColor = NSColor.white.withAlphaComponent(isAccent ? 0.28 : 0.14).cgColor
    }

    private func startAutoRepeat() {
        stopAutoRepeat()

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
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                self?.isPressed = false
            }
        }
    }

    override func mouseUp(with event: NSEvent) {
        stopAutoRepeat()
        isPressed = false
    }
}
