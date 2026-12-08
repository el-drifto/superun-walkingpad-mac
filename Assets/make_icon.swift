// Renders the app icon (AppIcon.icns) with AppKit.
// Usage: swift Assets/make_icon.swift   (run from the repo root)
import AppKit

func render(size: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let s = size / 1024

    // macOS icon body: 824pt rounded square centered in a 1024 canvas
    let body = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let path = NSBezierPath(roundedRect: body, xRadius: 185 * s, yRadius: 185 * s)

    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = 20 * s
    shadow.shadowOffset = NSSize(width: 0, height: -8 * s)
    shadow.set()
    NSColor.black.setFill()
    path.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    NSGradient(colors: [
        NSColor(calibratedRed: 0.10, green: 0.78, blue: 0.55, alpha: 1),
        NSColor(calibratedRed: 0.02, green: 0.45, blue: 0.42, alpha: 1),
    ])!.draw(in: path, angle: -90)

    // Treadmill belt
    let belt = NSBezierPath(roundedRect: NSRect(x: 230 * s, y: 235 * s, width: 564 * s, height: 64 * s),
                            xRadius: 32 * s, yRadius: 32 * s)
    NSColor.white.withAlphaComponent(0.95).setFill()
    belt.fill()
    // Motion lines on the belt
    NSColor(calibratedRed: 0.04, green: 0.55, blue: 0.46, alpha: 1).setFill()
    for i in 0..<4 {
        let x = (300 + CGFloat(i) * 120) * s
        NSBezierPath(roundedRect: NSRect(x: x, y: 259 * s, width: 60 * s, height: 16 * s),
                     xRadius: 8 * s, yRadius: 8 * s).fill()
    }

    // Walking figure (SF Symbol)
    let cfg = NSImage.SymbolConfiguration(pointSize: 440 * s, weight: .semibold)
        .applying(.init(paletteColors: [.white]))
    if let fig = NSImage(systemSymbolName: "figure.walk", accessibilityDescription: nil)?
        .withSymbolConfiguration(cfg) {
        let h = 500 * s
        let w = fig.size.width * h / fig.size.height
        fig.draw(in: NSRect(x: (1024 * s - w) / 2, y: 268 * s, width: w, height: h))
    }

    img.unlockFocus()
    return img
}

func png(_ img: NSImage, px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: "Assets/AppIcon.iconset")
try? fm.removeItem(at: iconset)
try! fm.createDirectory(at: iconset, withIntermediateDirectories: true)

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = base * scale
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try! png(render(size: CGFloat(px)), px: px).write(to: iconset.appendingPathComponent(name))
    }
}
try! png(render(size: 1024), px: 1024).write(to: URL(fileURLWithPath: "Assets/AppIcon.png"))
print("iconset written")
