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
// The outlines are read from Resources/AppIcon.icon, the icon of macOS 26 and later. docs/images/icon.svg and the Android
// launcher icon (android/app/src/main/res/drawable/ic_launcher_foreground.xml) have the same paths. Every corner is
// Apple's continuous one, not a quarter circle.
import AppKit
import SwiftUI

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

/// One layer of the mark, painted by `fill`. The drawings are Icon Composer's own, on a canvas the
/// size of the square.
func layer(_ name: String, in rect: NSRect, fill: () -> Void) {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("AppIcon.icon/Assets/\(name).svg")
    guard let drawing = NSImage(contentsOf: file) else { fatalError("could not read \(file.path)") }
    let context = NSGraphicsContext.current!.cgContext
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    drawing.draw(in: rect)
    context.setBlendMode(.sourceIn)
    fill()
    context.endTransparencyLayer()
}

func render(_ px: Int) -> Data {
    let size = CGFloat(px)
    let rep = bitmap(px) { bounds in
        // macOS icons cover ~80% of the canvas; the remaining margin is the system's standard padding.
        let inset = size * 0.1
        let rect = bounds.insetBy(dx: inset, dy: inset)
        let square = NSBezierPath(cgPath: RoundedRectangle(cornerRadius: rect.width * 0.225, style: .continuous).path(in: rect).cgPath)

        NSGradient(colors: [colour(style.top), colour(style.bottom)])!.draw(in: square, angle: -90)

        // Thin inner border: keeps the edge visible on dark desktops.
        (style.mac == 0xFFFFFF ? NSColor.white.withAlphaComponent(0.14) : NSColor.black.withAlphaComponent(0.08)).setStroke()
        square.lineWidth = max(1, size * 0.008)
        square.stroke()

        for (name, alpha) in [("screen", 0.12), ("mac", 1)] {
            layer(name, in: rect) { colour(style.mac, alpha).setFill(); rect.fill(using: .sourceIn) }
        }
        // The phone stands from 0.409 to 0.745 of the square's height, from the top.
        layer("phone", in: rect) {
            let ends = NSRect(x: rect.minX, y: rect.maxY - rect.height * 0.745, width: rect.width, height: rect.height * 0.336)
            NSGradient(colors: [colour(style.phoneTop), colour(style.phoneBottom)])!
                .draw(from: NSPoint(x: 0, y: ends.maxY), to: NSPoint(x: 0, y: ends.minY), options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
        }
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
