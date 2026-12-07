import AppKit
import Foundation

func renderIcon(size: Int, to url: URL) {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // macOS 标准圆角矩形底座
    let rect = NSRect(x: s * 0.08, y: s * 0.08, width: s * 0.84, height: s * 0.84)
    let corner = s * 0.19
    let basePath = NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner)

    let grad = NSGradient(colors: [
        NSColor(calibratedRed: 0.11, green: 0.15, blue: 0.28, alpha: 1.0),
        NSColor(calibratedRed: 0.18, green: 0.30, blue: 0.58, alpha: 1.0),
        NSColor(calibratedRed: 0.28, green: 0.45, blue: 0.85, alpha: 1.0)
    ])!
    grad.draw(in: basePath, angle: -45)

    // 2x2 磨砂玻璃小组件卡片网格
    let gridMargin = s * 0.21
    let gap = s * 0.06
    let tileSize = (s - gridMargin * 2 - gap) / 2
    let tileCorner = s * 0.065

    let tiles: [(CGFloat, CGFloat, NSColor)] = [
        (gridMargin, gridMargin + tileSize + gap, NSColor.white.withAlphaComponent(0.92)),
        (gridMargin + tileSize + gap, gridMargin + tileSize + gap, NSColor(calibratedRed: 0.42, green: 0.88, blue: 0.65, alpha: 0.92)),
        (gridMargin, gridMargin, NSColor(calibratedRed: 0.55, green: 0.72, blue: 1.0, alpha: 0.88)),
        (gridMargin + tileSize + gap, gridMargin, NSColor.white.withAlphaComponent(0.75))
    ]

    for (tx, ty, color) in tiles {
        let tileRect = NSRect(x: tx, y: ty, width: tileSize, height: tileSize)
        let tilePath = NSBezierPath(roundedRect: tileRect, xRadius: tileCorner, yRadius: tileCorner)
        color.setFill()
        tilePath.fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    if let data = rep.representation(using: .png, properties: [:]) {
        try? data.write(to: url)
    }
}

let iconsetURL = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try? FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in specs {
    renderIcon(size: px, to: iconsetURL.appendingPathComponent(name))
}
