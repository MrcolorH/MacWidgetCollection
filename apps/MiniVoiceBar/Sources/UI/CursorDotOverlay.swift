import AppKit

/// 远程鼠标跟随光圈：在鼠标真实位置绘制一个可穿透、最高层级的亮色准星，
/// 解决 Parsec 等远程桌面在平板端看不到 Mac 本地鼠标指针的问题。
@MainActor
final class CursorDotOverlay {
    private static let enabledKey = "MiniVoiceBar.CursorDotEnabled"

    private final class DotView: NSView {
        override func draw(_ dirtyRect: NSRect) {
            NSColor.clear.set()
            dirtyRect.fill()

            // 深色外描边，保证在纯白/浅色背景（如侧边栏列表）上依然清晰可见
            let outerRect = bounds.insetBy(dx: 2, dy: 2)
            let outerPath = NSBezierPath(ovalIn: outerRect)
            NSColor.black.withAlphaComponent(0.55).setStroke()
            outerPath.lineWidth = 4.0
            outerPath.stroke()

            // 亮黄色主圆环
            NSColor.systemYellow.withAlphaComponent(0.95).setStroke()
            outerPath.lineWidth = 2.2
            outerPath.stroke()

            // 中心红点，精准指示光标落点
            let centerRect = bounds.insetBy(dx: 8, dy: 8)
            let centerPath = NSBezierPath(ovalIn: centerRect)
            NSColor.systemRed.withAlphaComponent(0.95).setFill()
            centerPath.fill()
        }
    }

    private let dotSize: CGFloat = 22
    private var overlayWindow: NSWindow?
    private var globalMonitor: Any?
    private var localMonitor: Any?

    var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
            if isEnabled {
                start()
            } else {
                stop()
            }
        }
    }

    init() {
        if UserDefaults.standard.object(forKey: Self.enabledKey) == nil {
            self.isEnabled = true
        } else {
            self.isEnabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        }
    }

    func startIfEnabled() {
        if isEnabled {
            start()
        }
    }

    func start() {
        if overlayWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: dotSize, height: dotSize),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            window.contentView = DotView(frame: NSRect(x: 0, y: 0, width: dotSize, height: dotSize))
            overlayWindow = window
        }

        updatePosition()
        overlayWindow?.orderFrontRegardless()

        if globalMonitor == nil {
            let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] _ in
                Task { @MainActor in
                    self?.updatePosition()
                }
            }
        }

        if localMonitor == nil {
            let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
                self?.updatePosition()
                return event
            }
        }
    }

    func stop() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        overlayWindow?.orderOut(nil)
    }

    private func updatePosition() {
        guard let overlayWindow else { return }
        let loc = NSEvent.mouseLocation
        overlayWindow.setFrameOrigin(NSPoint(x: loc.x - dotSize / 2, y: loc.y - dotSize / 2))
    }
}
