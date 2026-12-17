import AppKit

/// 悬浮工具条主视图控制器：
/// - 自由横向悬浮时：默认最简第一行（听写、回车、退格、数字 + 小展开键 + 隐藏键），可展开第二行（复制、粘贴、全选）
/// - 吸附左右侧边时：单列纵向直接展示全部 7 个按键（听写、回车、退格、数字、复制、粘贴、全选），不再拆成两列
/// - 点击「数字」在任何形态下都独立展开虚拟数字键盘
@MainActor
final class ToolbarViewController: NSViewController {
    private let primaryActions: [ToolbarAction]
    private let secondaryActions: [ToolbarAction]
    private let onKeyStroke: (KeyStrokeAction) -> Void
    private let onActionTriggered: ((ToolbarAction) -> Void)?
    private let onHide: () -> Void

    var onLayoutChange: ((NSSize) -> Void)?

    private var dockEdge: DockEdge = .floatingHorizontal
    private var isSecondaryExpanded = false
    private var isKeypadExpanded = false
    private var isDictationActive = false

    private var rootStack: NSStackView?
    private var keypadSectionView: NSView?
    private var secondarySectionView: NSView?
    private var dictationButton: TouchButton?
    private var keypadToggleButton: TouchButton?
    private var expandChevronButton: CompactToggleButton?

    init(
        primaryActions: [ToolbarAction],
        secondaryActions: [ToolbarAction],
        onKeyStroke: @escaping (KeyStrokeAction) -> Void,
        onActionTriggered: ((ToolbarAction) -> Void)? = nil,
        onHide: @escaping () -> Void
    ) {
        self.primaryActions = primaryActions
        self.secondaryActions = secondaryActions
        self.onKeyStroke = onKeyStroke
        self.onActionTriggered = onActionTriggered
        self.onHide = onHide
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 同步系统听写激活态到「听写」按钮
    func setDictationActive(_ active: Bool) {
        isDictationActive = active
        dictationButton?.isRecording = active
    }

    /// 切换停靠形态（横向悬浮 / 左侧竖排 / 右侧竖排）并重建对应方向布局
    func setDockEdge(_ edge: DockEdge) {
        guard edge != dockEdge else { return }
        dockEdge = edge
        rebuildLayout()
        notifyLayoutChanged()
    }

    override func loadView() {
        let visualEffectView = NSVisualEffectView()
        visualEffectView.material = .hudWindow
        visualEffectView.blendingMode = .behindWindow
        visualEffectView.state = .active
        visualEffectView.appearance = NSAppearance(named: .darkAqua)
        visualEffectView.wantsLayer = true
        visualEffectView.maskImage = Self.makeRoundedMaskImage(cornerRadius: 18)
        visualEffectView.layer?.cornerRadius = 18
        visualEffectView.layer?.masksToBounds = true
        visualEffectView.layer?.borderWidth = 1
        visualEffectView.layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        self.view = visualEffectView

        rebuildLayout()
    }

    private func rebuildLayout() {
        rootStack?.removeFromSuperview()
        rootStack = nil
        keypadSectionView = nil
        secondarySectionView = nil
        dictationButton = nil
        keypadToggleButton = nil
        expandChevronButton = nil

        let stack = NSStackView()
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let keypadSection = makeKeypadSection(isVerticalDock: dockEdge.isVertical)
        keypadSection.isHidden = !isKeypadExpanded
        self.keypadSectionView = keypadSection

        switch dockEdge {
        case .floatingHorizontal:
            stack.orientation = .vertical
            stack.alignment = .centerX

            let primaryRow = makeHorizontalPrimaryRow()
            let secondarySection = makeHorizontalSecondarySection()
            secondarySection.isHidden = !isSecondaryExpanded
            self.secondarySectionView = secondarySection

            stack.addArrangedSubview(keypadSection)
            stack.addArrangedSubview(primaryRow)
            stack.addArrangedSubview(secondarySection)

        case .right:
            // 吸附右侧边：默认紧凑单列，折叠区与数字键盘均向左侧屏幕内展开，避免侧边过长
            stack.orientation = .horizontal
            stack.alignment = .centerY
            let secondarySection = makeVerticalSecondarySection(isRightDock: true)
            secondarySection.isHidden = !isSecondaryExpanded
            self.secondarySectionView = secondarySection

            stack.addArrangedSubview(keypadSection)
            stack.addArrangedSubview(secondarySection)
            stack.addArrangedSubview(makeVerticalPrimaryColumn(isRightDock: true))

        case .left:
            // 吸附左侧边：默认紧凑单列，折叠区与数字键盘均向右侧屏幕内展开
            stack.orientation = .horizontal
            stack.alignment = .centerY
            let secondarySection = makeVerticalSecondarySection(isRightDock: false)
            secondarySection.isHidden = !isSecondaryExpanded
            self.secondarySectionView = secondarySection

            stack.addArrangedSubview(makeVerticalPrimaryColumn(isRightDock: false))
            stack.addArrangedSubview(secondarySection)
            stack.addArrangedSubview(keypadSection)
        }

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: view.topAnchor),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        self.rootStack = stack
    }

    private func makeKeypadSection(isVerticalDock: Bool) -> NSView {
        let keypad = NumericKeypadView { [weak self] keyStroke in
            self?.onKeyStroke(keyStroke)
        }

        if isVerticalDock {
            let divider = makeVerticalDivider(height: 200)
            let views: [NSView] = (dockEdge == .right) ? [keypad, divider] : [divider, keypad]
            let sectionStack = NSStackView(views: views)
            sectionStack.orientation = .horizontal
            sectionStack.alignment = .centerY
            sectionStack.spacing = 10
            sectionStack.translatesAutoresizingMaskIntoConstraints = false
            return sectionStack
        } else {
            let divider = makeHorizontalDivider()
            let sectionStack = NSStackView(views: [keypad, divider])
            sectionStack.orientation = .vertical
            sectionStack.alignment = .centerX
            sectionStack.spacing = 10
            sectionStack.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                divider.widthAnchor.constraint(equalTo: keypad.widthAnchor)
            ])
            return sectionStack
        }
    }

    /// 侧边吸附时的主列（紧凑模式：听写、回车、退格、数字 + 展开常用键 + 隐藏）
    private func makeVerticalPrimaryColumn(isRightDock: Bool) -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        stack.addArrangedSubview(makeDragHandle(isVerticalDock: true))

        for action in primaryActions {
            stack.addArrangedSubview(makeActionButton(action))
        }

        stack.addArrangedSubview(makeKeypadToggleButton())

        let expandButton = CompactToggleButton(
            collapsedSymbol: isRightDock ? "chevron.left" : "chevron.right",
            expandedSymbol: isRightDock ? "chevron.right" : "chevron.left",
            toolTip: "展开/收起常用快捷键",
            size: NSSize(width: 86, height: 34)
        ) { [weak self] in
            self?.toggleSecondaryRow()
        }
        expandButton.isExpanded = isSecondaryExpanded
        self.expandChevronButton = expandButton
        stack.addArrangedSubview(expandButton)

        let divider = makeHorizontalDivider()
        NSLayoutConstraint.activate([divider.widthAnchor.constraint(equalToConstant: 44)])
        stack.addArrangedSubview(divider)
        stack.addArrangedSubview(makeHideButton())

        return stack
    }

    /// 侧边吸附时向内侧展开的常用编辑区（2列×3行网格，高度紧凑不挤外框）
    private func makeVerticalSecondarySection(isRightDock: Bool) -> NSView {
        let gridStack = NSStackView()
        gridStack.orientation = .vertical
        gridStack.alignment = .centerX
        gridStack.spacing = 10
        gridStack.translatesAutoresizingMaskIntoConstraints = false

        for rowStart in stride(from: 0, to: secondaryActions.count, by: 2) {
            let rowStack = NSStackView()
            rowStack.orientation = .horizontal
            rowStack.alignment = .centerY
            rowStack.spacing = 10
            rowStack.translatesAutoresizingMaskIntoConstraints = false

            let rowEnd = min(rowStart + 2, secondaryActions.count)
            for index in rowStart..<rowEnd {
                rowStack.addArrangedSubview(makeActionButton(secondaryActions[index]))
            }
            gridStack.addArrangedSubview(rowStack)
        }

        let divider = makeVerticalDivider(height: 200)
        let views: [NSView] = isRightDock ? [gridStack, divider] : [divider, gridStack]
        let sectionStack = NSStackView(views: views)
        sectionStack.orientation = .horizontal
        sectionStack.alignment = .centerY
        sectionStack.spacing = 12
        sectionStack.translatesAutoresizingMaskIntoConstraints = false
        return sectionStack
    }

    /// 横向悬浮时的第一行（最简状态）
    private func makeHorizontalPrimaryRow() -> NSView {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        stack.addArrangedSubview(makeDragHandle(isVerticalDock: false))

        for action in primaryActions {
            stack.addArrangedSubview(makeActionButton(action))
        }

        stack.addArrangedSubview(makeKeypadToggleButton())

        let expandButton = CompactToggleButton(
            collapsedSymbol: "chevron.down",
            expandedSymbol: "chevron.up",
            toolTip: "展开/收起常用快捷键",
            size: NSSize(width: 38, height: 66)
        ) { [weak self] in
            self?.toggleSecondaryRow()
        }
        expandButton.isExpanded = isSecondaryExpanded
        self.expandChevronButton = expandButton
        stack.addArrangedSubview(expandButton)

        stack.addArrangedSubview(makeVerticalDivider(height: 32))
        stack.addArrangedSubview(makeHideButton())

        return stack
    }

    /// 横向悬浮时的第二行（可展开编辑区：复制、粘贴、全选）
    private func makeHorizontalSecondarySection() -> NSView {
        let buttonsStack = NSStackView()
        buttonsStack.orientation = .horizontal
        buttonsStack.alignment = .centerY
        buttonsStack.spacing = 8
        buttonsStack.translatesAutoresizingMaskIntoConstraints = false

        for action in secondaryActions {
            buttonsStack.addArrangedSubview(makeActionButton(action))
        }

        let divider = makeHorizontalDivider()
        let sectionStack = NSStackView(views: [divider, buttonsStack])
        sectionStack.orientation = .vertical
        sectionStack.alignment = .centerX
        sectionStack.spacing = 10
        sectionStack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            divider.widthAnchor.constraint(equalTo: buttonsStack.widthAnchor)
        ])
        return sectionStack
    }

    private func makeActionButton(_ action: ToolbarAction) -> TouchButton {
        let button = TouchButton(
            action: action,
            supportsRepeat: action.id == "backspace"
        ) { [weak self] in
            guard let self else { return }
            self.onActionTriggered?(action)
            self.onKeyStroke(action.keyStroke)
        }
        if action.id == "dictation" {
            button.isRecording = isDictationActive
            self.dictationButton = button
        }
        return button
    }

    private func makeKeypadToggleButton() -> TouchButton {
        let keypadButton = TouchButton(
            title: "数字",
            symbolName: "number.square.fill",
            isAccent: false
        ) { [weak self] in
            self?.toggleNumericKeypad()
        }
        keypadButton.isSelected = isKeypadExpanded
        self.keypadToggleButton = keypadButton
        return keypadButton
    }

    private func toggleNumericKeypad() {
        isKeypadExpanded.toggle()
        keypadSectionView?.isHidden = !isKeypadExpanded
        keypadToggleButton?.isSelected = isKeypadExpanded
        notifyLayoutChanged()
    }

    private func toggleSecondaryRow() {
        isSecondaryExpanded.toggle()
        secondarySectionView?.isHidden = !isSecondaryExpanded
        expandChevronButton?.isExpanded = isSecondaryExpanded
        notifyLayoutChanged()
    }

    private func notifyLayoutChanged() {
        view.layoutSubtreeIfNeeded()
        onLayoutChange?(view.fittingSize)
    }

    private func makeDragHandle(isVerticalDock: Bool) -> NSView {
        let wrapper = NSView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            wrapper.widthAnchor.constraint(equalToConstant: isVerticalDock ? 36 : 10),
            wrapper.heightAnchor.constraint(equalToConstant: isVerticalDock ? 10 : 36)
        ])

        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.28).cgColor
        pill.layer?.cornerRadius = 2
        pill.translatesAutoresizingMaskIntoConstraints = false

        wrapper.addSubview(pill)
        NSLayoutConstraint.activate([
            pill.centerXAnchor.constraint(equalTo: wrapper.centerXAnchor),
            pill.centerYAnchor.constraint(equalTo: wrapper.centerYAnchor),
            pill.widthAnchor.constraint(equalToConstant: isVerticalDock ? 24 : 4),
            pill.heightAnchor.constraint(equalToConstant: isVerticalDock ? 4 : 24)
        ])

        return wrapper
    }

    private func makeVerticalDivider(height: CGFloat) -> NSView {
        let divider = NSView()
        divider.wantsLayer = true
        divider.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.16).cgColor
        divider.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            divider.widthAnchor.constraint(equalToConstant: 1),
            divider.heightAnchor.constraint(equalToConstant: height)
        ])
        return divider
    }

    private func makeHorizontalDivider() -> NSView {
        let divider = NSView()
        divider.wantsLayer = true
        divider.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
        divider.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            divider.heightAnchor.constraint(equalToConstant: 1)
        ])
        return divider
    }

    private static func makeRoundedMaskImage(cornerRadius: CGFloat) -> NSImage {
        let edge = cornerRadius * 2 + 2
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(
            top: cornerRadius,
            left: cornerRadius,
            bottom: cornerRadius,
            right: cornerRadius
        )
        image.resizingMode = .stretch
        return image
    }

    private func makeHideButton() -> NSView {
        CompactIconButton(
            symbolName: "xmark",
            toolTip: "隐藏悬浮条（点击顶部菜单栏图标可重新打开）",
            diameter: 28
        ) { [weak self] in
            self?.onHide()
        }
    }
}

/// 紧凑型展开/收起图标按钮（不抢焦点、首次点击即触发）
@MainActor
private final class CompactToggleButton: NSView, InstantTapTarget {
    private let collapsedSymbol: String
    private let expandedSymbol: String
    private let onTap: () -> Void
    private let iconView = NSImageView()

    var isExpanded = false {
        didSet { updateAppearance() }
    }

    private var isPressed = false {
        didSet { updateAppearance() }
    }

    private var isHovered = false {
        didSet { updateAppearance() }
    }

    init(
        collapsedSymbol: String,
        expandedSymbol: String,
        toolTip: String,
        size: NSSize,
        onTap: @escaping () -> Void
    ) {
        self.collapsedSymbol = collapsedSymbol
        self.expandedSymbol = expandedSymbol
        self.onTap = onTap
        super.init(frame: .zero)
        self.toolTip = toolTip
        setupUI(size: size)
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

    private func setupUI(size: NSSize) {
        wantsLayer = true
        layer?.cornerRadius = 11
        layer?.masksToBounds = true

        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: size.width),
            heightAnchor.constraint(equalToConstant: size.height)
        ])

        iconView.contentTintColor = .white
        iconView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor)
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
        let symbolName = isExpanded ? expandedSymbol : collapsedSymbol
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .bold)
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "展开")?
            .withSymbolConfiguration(config)

        let baseColor: NSColor = isExpanded ? .systemBlue : .white
        let alpha: CGFloat
        if isPressed {
            alpha = isExpanded ? 0.95 : 0.30
        } else if isHovered {
            alpha = isExpanded ? 0.85 : 0.20
        } else {
            alpha = isExpanded ? 0.72 : 0.12
        }

        layer?.backgroundColor = baseColor.withAlphaComponent(alpha).cgColor
        layer?.borderWidth = 0.5
        layer?.borderColor = NSColor.white.withAlphaComponent(isExpanded ? 0.28 : 0.14).cgColor
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        isPressed = false
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        onTap()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.isPressed = false
        }
    }

    override func mouseUp(with event: NSEvent) {
        isPressed = false
    }
}

/// 紧凑型圆形图标按钮（用于隐藏 × 按钮，同样支持首次点击即响应且不被拖动劫持）
@MainActor
private final class CompactIconButton: NSView, InstantTapTarget {
    private let onTap: () -> Void
    private var isPressed = false { didSet { updateAppearance() } }
    private var isHovered = false { didSet { updateAppearance() } }

    init(symbolName: String, toolTip: String, diameter: CGFloat, onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        self.toolTip = toolTip

        wantsLayer = true
        layer?.cornerRadius = diameter / 2
        layer?.masksToBounds = true
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: diameter),
            heightAnchor.constraint(equalToConstant: diameter)
        ])

        let iconView = NSImageView()
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .bold)
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: toolTip)?
            .withSymbolConfiguration(config)
        iconView.contentTintColor = NSColor.white.withAlphaComponent(0.78)
        iconView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        updateAppearance()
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

    private func updateAppearance() {
        let alpha: CGFloat = isPressed ? 0.30 : (isHovered ? 0.20 : 0.10)
        layer?.backgroundColor = NSColor.white.withAlphaComponent(alpha).cgColor
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false; isPressed = false }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        onTap()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.isPressed = false
        }
    }

    override func mouseUp(with event: NSEvent) { isPressed = false }
}
