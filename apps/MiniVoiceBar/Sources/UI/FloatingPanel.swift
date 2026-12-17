import AppKit

/// 悬浮窗停靠形态：自由横向悬浮 / 吸附左侧边竖排 / 吸附右侧边竖排
enum DockEdge: Equatable {
    case floatingHorizontal
    case left
    case right

    var isVertical: Bool {
        self == .left || self == .right
    }
}

/// 标记支持「每次点击都按当前真实坐标直接命中」的触控按钮，
/// 彻底绕过 macOS AppKit 在短时间连点（clickCount >= 2）时把点击粘滞到上一个按钮的行为。
@MainActor
protocol InstantTapTarget: AnyObject {
    func handleDirectMouseDown(with event: NSEvent)
    func handleDirectMouseUp(with event: NSEvent)
}

@MainActor
extension InstantTapTarget where Self: NSView {
    func handleDirectMouseDown(with event: NSEvent) {
        mouseDown(with: event)
    }

    func handleDirectMouseUp(with event: NSEvent) {
        mouseUp(with: event)
    }
}

/// 核心悬浮窗口：采用 nonactivatingPanel，不抢焦点，支持拖到屏幕左右侧边自动竖排吸附
@MainActor
final class FloatingPanel: NSPanel {
    private weak var activeTapTarget: InstantTapTarget?
    private var isDraggingWindow = false
    private var dragStartOrigin: NSPoint = .zero

    private(set) var dockEdge: DockEdge = .floatingHorizontal
    var onDockEdgeChanged: ((DockEdge) -> Void)?

    /// 距离屏幕左右边缘小于该像素时触发侧边吸附
    private let edgeSnapThreshold: CGFloat = 72
    private let edgeInset: CGFloat = 4

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )

        configureBehavior()
    }

    private func configureBehavior() {
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isFloatingPanel = true
        hidesOnDeactivate = false
        isMovableByWindowBackground = true

        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        animationBehavior = .utilityWindow
    }

    /// 明确禁止成为 key / main 窗口，从机制上保证不抢焦点
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// 拦截鼠标事件：
    /// 1. 触控按钮严格按当前真实坐标直派点击，消除连点粘滞
    /// 2. 拖动窗口空白处松手时检测是否靠近屏幕左右边缘，自动吸附并切换横/竖排
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            if let hitView = contentView?.hitTest(event.locationInWindow),
               let target = hitView as? InstantTapTarget {
                activeTapTarget?.handleDirectMouseUp(with: event)
                activeTapTarget = target
                target.handleDirectMouseDown(with: event)
                return
            }
            isDraggingWindow = true
            dragStartOrigin = frame.origin

        case .leftMouseUp:
            if let target = activeTapTarget {
                activeTapTarget = nil
                target.handleDirectMouseUp(with: event)
                return
            }

            super.sendEvent(event)
            if isDraggingWindow {
                isDraggingWindow = false
                let moved = hypot(frame.origin.x - dragStartOrigin.x, frame.origin.y - dragStartOrigin.y) > 4
                if moved {
                    evaluateEdgeSnapAfterDrag()
                }
            }
            return

        default:
            break
        }

        super.sendEvent(event)
    }

    /// 拖动松手后判断是否贴近屏幕左右边缘，并触发形态切换或吸附对齐
    private func evaluateEdgeSnapAfterDrag() {
        guard let screen = screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let currentFrame = frame

        let targetEdge: DockEdge
        if currentFrame.maxX >= visible.maxX - edgeSnapThreshold {
            targetEdge = .right
        } else if currentFrame.minX <= visible.minX + edgeSnapThreshold {
            targetEdge = .left
        } else {
            targetEdge = .floatingHorizontal
        }

        if targetEdge != dockEdge {
            dockEdge = targetEdge
            onDockEdgeChanged?(targetEdge)
        } else if targetEdge.isVertical {
            // 已经在侧边吸附态下上下微调位置时，松手后自动重新贴紧边缘
            resizeForCurrentDock(to: currentFrame.size, animated: true)
        }
    }

    /// 默认定位到屏幕右侧贴边、中下方不贴底的位置（自动切换为右侧单列竖排）
    func positionAtRightLowerMiddle(minBottomMargin: CGFloat = 88) {
        if dockEdge != .right {
            dockEdge = .right
            onDockEdgeChanged?(.right)
        }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let size = frame.size
        let x = visible.maxX - size.width - edgeInset
        let preferredY = visible.minY + max(minBottomMargin, (visible.height - size.height) * 0.22)
        let y = max(visible.minY + minBottomMargin, min(preferredY, visible.maxY - size.height - 8))
        setFrameOrigin(NSPoint(x: x, y: y))
    }

    /// 定位到主屏幕底部居中（恢复横向悬浮态）
    func positionAtBottomCenter(bottomMargin: CGFloat = 96) {
        if dockEdge != .floatingHorizontal {
            dockEdge = .floatingHorizontal
            onDockEdgeChanged?(.floatingHorizontal)
        }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visibleFrame = screen.visibleFrame
        let x = visibleFrame.midX - frame.width / 2
        let y = visibleFrame.minY + bottomMargin
        setFrameOrigin(NSPoint(x: x, y: y))
    }

    /// 按当前停靠边自适应调整窗口尺寸：
    /// - 吸附右侧：右边缘始终紧贴屏幕右边，展开内容向左延伸
    /// - 吸附左侧：左边缘始终紧贴屏幕左边，展开内容向右延伸
    /// - 自由横向：底部与水平中心保持稳定，展开内容向上延伸
    func resizeForCurrentDock(to newSize: NSSize, animated: Bool = true) {
        let oldFrame = frame
        let screen = self.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1920, height: 1080)

        var newX: CGFloat
        var newY: CGFloat

        switch dockEdge {
        case .right:
            newX = visible.maxX - newSize.width - edgeInset
            newY = oldFrame.midY - newSize.height / 2

        case .left:
            newX = visible.minX + edgeInset
            newY = oldFrame.midY - newSize.height / 2

        case .floatingHorizontal:
            newX = oldFrame.midX - newSize.width / 2
            newY = oldFrame.minY
        }

        newX = max(visible.minX + edgeInset, min(newX, visible.maxX - newSize.width - edgeInset))
        newY = max(visible.minY + 8, min(newY, visible.maxY - newSize.height - 8))

        let targetFrame = NSRect(origin: NSPoint(x: newX, y: newY), size: newSize)
        setFrame(targetFrame, display: true, animate: animated)
        invalidateShadow()
    }
}
