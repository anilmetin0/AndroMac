// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

// Generates the app icon from source: the repository keeps no binary image files.
// build.sh compiles and invokes it:  make-icon <output.iconset directory>
// and, for the icons to choose from in Settings:  make-icon <output.png> navy|teal|forest|sunset|graphite|light
//
// Design: an Android phone in front of a Mac, standing on the same line. The proportions are the
// devices' own: the lid is 54 x 38 (a MacBook's, 1.41), its screen 1.57, the phone's screen 19.5:9. Lines
// are 5 thick, and the phone cuts the Mac behind it exactly 3 away from its own outline. The mark
// is two thirds of the square wide, in its exact middle.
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

/// The square, the Mac and the phone, each from top to bottom.
struct Style {
    let top, bottom, mac, macBottom, phoneTop, phoneBottom: Int
    var light: Bool { mac != 0xFFFFFF }
}
let styles = [
    "navy": Style(top: 0x315E93, bottom: 0x0D1C33, mac: 0xFFFFFF, macBottom: 0xE4EAF2, phoneTop: 0x70F0AC, phoneBottom: 0x3DCD80),
    "teal": Style(top: 0x1E6774, bottom: 0x022027, mac: 0xFFFFFF, macBottom: 0xE1ECEE, phoneTop: 0x8BF7CF, phoneBottom: 0x5AD9A6),
    "forest": Style(top: 0x246B4E, bottom: 0x052217, mac: 0xFFFFFF, macBottom: 0xE3ECE7, phoneTop: 0xAEFDC9, phoneBottom: 0x7CE59E),
    "sunset": Style(top: 0x984357, bottom: 0x26122F, mac: 0xFFFFFF, macBottom: 0xF0E6EB, phoneTop: 0xFECF86, phoneBottom: 0xFBA355),
    "graphite": Style(top: 0x494D54, bottom: 0x15171B, mac: 0xFFFFFF, macBottom: 0xE5EAF2, phoneTop: 0x70F0AC, phoneBottom: 0x3DCD80),
    "light": Style(top: 0xFCFDFF, bottom: 0xDCE4EC, mac: 0x274875, macBottom: 0x162A47, phoneTop: 0x48D98D, phoneBottom: 0x2AB36C),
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

/// A drawing of the mark, on a canvas the size of the square. They are Icon Composer's own.
func drawing(_ name: String) -> NSImage {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("AppIcon.icon/Assets/\(name).svg")
    guard let image = NSImage(contentsOf: file) else { fatalError("could not read \(file.path)") }
    return image
}

/// One layer of the mark from `top` to `bottom`, which are heights in `rect`. With a `unit`, the mark's
/// own measure, it casts a soft shadow.
func layer(_ name: String, in rect: NSRect, _ colours: [NSColor], from top: CGFloat, to bottom: CGFloat, unit: CGFloat = 0) {
    let context = NSGraphicsContext.current!.cgContext
    context.saveGState()
    if unit > 0 {
        context.setShadow(offset: CGSize(width: 0, height: -0.9 * unit), blur: 2.2 * unit,
                          color: colour(style.light ? style.macBottom : style.bottom, 0.3).cgColor)
    }
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    drawing(name).draw(in: rect)
    context.setBlendMode(.sourceIn)
    NSGradient(colors: colours.count > 1 ? colours : colours + colours)!.draw(from: NSPoint(x: 0, y: rect.maxY - rect.height * top), to: NSPoint(x: 0, y: rect.maxY - rect.height * bottom),
                                      options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
    context.endTransparencyLayer()
    context.restoreGState()
}

func render(_ px: Int) -> Data {
    let size = CGFloat(px)
    let rep = bitmap(px) { bounds in
        // macOS icons cover ~80% of the canvas; the remaining margin is the system's standard padding.
        let inset = size * 0.1
        let rect = bounds.insetBy(dx: inset, dy: inset)
        let square = NSBezierPath(cgPath: RoundedRectangle(cornerRadius: rect.width * 0.225, style: .continuous).path(in: rect).cgPath)
        let context = NSGraphicsContext.current!.cgContext
        let unit = rect.width * 0.009852

        NSGradient(colors: [colour(style.top), colour(style.bottom)])!.draw(in: square, angle: -90)
        context.saveGState()
        square.addClip()
        // Thin inner border, brightest at the top: keeps the edge visible on dark desktops.
        context.addPath(square.cgPath.copy(strokingWithWidth: max(2, size * 0.007), lineCap: .butt, lineJoin: .round, miterLimit: 1))
        context.clip()
        (style.light ? NSGradient(colors: [colour(0x8FA3B8, 0.18), colour(0x8FA3B8, 0.45)])! : NSGradient(colors: [colour(0xFFFFFF, 0.22), colour(0xFFFFFF, 0.05)])!)
            .draw(in: rect, angle: -90)
        context.restoreGState()

        // The Mac's screen is a pane of the tile's own dark: a white film over it looked washed out.
        layer("screen", in: rect, style.light ? [colour(style.mac, 0.1), colour(style.mac, 0.05)]
                                              : [colour(style.bottom, 0.46), colour(style.bottom, 0.26)], from: 0.323, to: 0.599)
        layer("mac", in: rect, [colour(style.mac), colour(style.macBottom)], from: 0.273, to: 0.727, unit: unit)
        // The phone's body belongs to the Mac's layer, in one colour with it; this is its screen.
        layer("phone", in: rect, [colour(style.phoneTop), colour(style.phoneBottom)], from: 0.415, to: 0.727)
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
