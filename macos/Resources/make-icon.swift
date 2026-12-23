// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

// Generates the app icon from source: the repository keeps no binary image files.
// build.sh compiles and invokes it:  make-icon <output.iconset directory>
// and, for the icons to choose from in Settings:  make-icon <output.png> navy|graphite|light
//
// Design: an Android phone in front of a Mac, standing on the same line. The proportions are the
// devices' own: the screen is 54 x 38 (a MacBook's lid, 1.41), the phone 15.2 x 31.6 (2.09). Lines
// are 5 thick and everything that does not touch is 3 apart. The mark is 0.72 of the square wide,
// in its exact middle.
//
// Resources/AppIcon.icon (macOS 26 and later), docs/images/icon.svg and the Android launcher icon (android/app/src/main/res/drawable/
// ic_launcher_foreground.xml) draw the same outlines from the same coordinates.
import AppKit

let out = CommandLine.arguments.dropFirst().first ?? "AppIcon.iconset"

func colour(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

/// The square from top to bottom, the Mac, and the phone from top to bottom.
struct Style { let top, bottom, mac, phoneTop, phoneBottom: Int }
let styles = [
    "navy": Style(top: 0x2A5385, bottom: 0x11233A, mac: 0xFFFFFF, phoneTop: 0x5FE8A0, phoneBottom: 0x34D07F),
    "graphite": Style(top: 0x3A4048, bottom: 0x171A1F, mac: 0xFFFFFF, phoneTop: 0x5FE8A0, phoneBottom: 0x34D07F),
    "light": Style(top: 0xFFFFFF, bottom: 0xE3E9F1, mac: 0x1D3B62, phoneTop: 0x38CE82, phoneBottom: 0x1FAE66),
]
let style = styles[CommandLine.arguments.dropFirst(2).first ?? "navy"]!

/// In a headless process (no NSApplication) the only reliable way is drawing into an explicit
/// bitmap context.
func bitmap(_ px: Int, draw: (NSRect) -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw(NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

/// The space the mark is drawn in, y down.
let markSize = NSSize(width: 67.7, height: 46)
let phone = NSBezierPath(roundedRect: NSRect(x: 52.5, y: 14.4, width: 15.2, height: 31.6), xRadius: 4.2, yRadius: 4.2)

/// The Mac: its faintly lit screen, its frame and its base. The lines end round, 3 away from
/// the phone in front.
func drawMac() {
    NSGraphicsContext.saveGraphicsState()
    let clear = NSBezierPath(rect: NSRect(x: -5, y: -5, width: 90, height: 70))
    clear.append(NSBezierPath(roundedRect: NSRect(x: 49.5, y: 11.4, width: 40, height: 50), xRadius: 7.2, yRadius: 7.2))
    clear.windingRule = .evenOdd
    clear.addClip()
    colour(style.mac, 0.12).setFill()
    NSBezierPath(roundedRect: NSRect(x: 10, y: 5, width: 44, height: 28), xRadius: 3, yRadius: 3).fill()
    NSGraphicsContext.restoreGraphicsState()

    let lines = NSBezierPath()
    lines.move(to: NSPoint(x: 47, y: 35.5))
    lines.appendArc(from: NSPoint(x: 7.5, y: 35.5), to: NSPoint(x: 7.5, y: 2.5), radius: 5.5)
    lines.appendArc(from: NSPoint(x: 7.5, y: 2.5), to: NSPoint(x: 56.5, y: 2.5), radius: 5.5)
    lines.appendArc(from: NSPoint(x: 56.5, y: 2.5), to: NSPoint(x: 56.5, y: 8.9), radius: 5.5)
    lines.line(to: NSPoint(x: 56.5, y: 8.9))
    lines.move(to: NSPoint(x: 2.5, y: 43.5))
    lines.line(to: NSPoint(x: 47, y: 43.5))
    lines.lineWidth = 5
    lines.lineCapStyle = .round
    colour(style.mac).setStroke()
    lines.stroke()
}

func render(_ px: Int) -> Data {
    let size = CGFloat(px)
    let rep = bitmap(px) { bounds in
        // macOS icons cover ~80% of the canvas; the remaining margin is the system's standard padding.
        let inset = size * 0.1
        let rect = bounds.insetBy(dx: inset, dy: inset)
        let square = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)

        NSGradient(colors: [colour(style.top), colour(style.bottom)])!.draw(in: square, angle: -90)

        // Thin inner border: keeps the edge visible on dark desktops.
        (style.mac == 0xFFFFFF ? NSColor.white.withAlphaComponent(0.14) : NSColor.black.withAlphaComponent(0.08)).setStroke()
        square.lineWidth = max(1, size * 0.008)
        square.stroke()

        // The mark's own space onto the middle of the square (flip y).
        let scale = rect.width * 0.72 / markSize.width
        let context = NSGraphicsContext.current!.cgContext
        context.translateBy(x: rect.midX - markSize.width * scale / 2, y: rect.midY + markSize.height * scale / 2)
        context.scaleBy(x: scale, y: -scale)
        drawMac()
        NSGradient(colors: [colour(style.phoneTop), colour(style.phoneBottom)])!.draw(in: phone, angle: 90)
    }
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("could not produce PNG") }
    return png
}

if out.hasSuffix(".png") {
    try render(512).write(to: URL(fileURLWithPath: out))
    exit(0)
}
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

// The names iconutil expects.
let sizes: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, px) in sizes {
    try render(px).write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
}
print("iconset: \(out)")
