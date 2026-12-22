// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

// Generates the app icon from source: the repository keeps no binary image files.
// build.sh compiles and invokes it:  make-icon <output.iconset directory>
//
// Design: the phone in front of the Mac, on a navy square, standing on the same line. The screen is
// 56 x 38 like a MacBook's and in the middle of its base; the phone is 16.5 x 33 and ends where the
// base would. The mark is 0.72 of the square wide, in its exact middle.
//
// docs/images/icon.svg and the Android launcher icon (android/app/src/main/res/drawable/
// ic_launcher_foreground.xml) draw the same outlines from the same coordinates.
import AppKit

let out = CommandLine.arguments.dropFirst().first ?? "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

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
let markSize = NSSize(width: 66, height: 46)

/// The Mac: screen and base, cut off 4 before the phone that stands in front of them.
func mac() -> NSBezierPath {
    let path = NSBezierPath()
    // The screen's outline, 6 thick: along the outside, then back along the inside.
    path.move(to: NSPoint(x: 61, y: 9))
    path.appendArc(from: NSPoint(x: 61, y: 0), to: NSPoint(x: 5, y: 0), radius: 9)
    path.appendArc(from: NSPoint(x: 5, y: 0), to: NSPoint(x: 5, y: 38), radius: 9)
    path.appendArc(from: NSPoint(x: 5, y: 38), to: NSPoint(x: 45.5, y: 38), radius: 9)
    path.line(to: NSPoint(x: 45.5, y: 38))
    path.line(to: NSPoint(x: 45.5, y: 32))
    path.appendArc(from: NSPoint(x: 11, y: 32), to: NSPoint(x: 11, y: 6), radius: 3)
    path.appendArc(from: NSPoint(x: 11, y: 6), to: NSPoint(x: 55, y: 6), radius: 3)
    path.appendArc(from: NSPoint(x: 55, y: 6), to: NSPoint(x: 55, y: 9), radius: 3)
    path.close()
    // The base.
    path.move(to: NSPoint(x: 45.5, y: 40))
    path.appendArc(from: NSPoint(x: 0, y: 40), to: NSPoint(x: 0, y: 46), radius: 3)
    path.appendArc(from: NSPoint(x: 0, y: 46), to: NSPoint(x: 45.5, y: 46), radius: 3)
    path.line(to: NSPoint(x: 45.5, y: 46))
    path.close()
    return path
}

func phone() -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: 49.5, y: 13, width: 16.5, height: 33), xRadius: 5, yRadius: 5)
}

let mint = NSColor(srgbRed: 0.455, green: 0.894, blue: 0.808, alpha: 1)   // #74E4CE

func render(_ px: Int) -> Data {
    let size = CGFloat(px)
    let rep = bitmap(px) { bounds in
        // macOS icons cover ~80% of the canvas; the remaining margin is the system's standard padding.
        let inset = size * 0.1
        let rect = bounds.insetBy(dx: inset, dy: inset)
        let square = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)

        // The Android background's gradient: #2A5385 at the top, #11233A at the bottom.
        NSGradient(colors: [
            NSColor(srgbRed: 0.165, green: 0.325, blue: 0.522, alpha: 1),
            NSColor(srgbRed: 0.067, green: 0.137, blue: 0.227, alpha: 1),
        ])!.draw(in: square, angle: -90)

        // Thin inner border: keeps the edge visible on dark desktops.
        NSColor.white.withAlphaComponent(0.14).setStroke()
        square.lineWidth = max(1, size * 0.008)
        square.stroke()

        // The mark's own space onto the middle of the square (flip y).
        let scale = rect.width * 0.72 / markSize.width
        var transform = AffineTransform(translationByX: rect.midX - markSize.width * scale / 2,
                                        byY: rect.midY + markSize.height * scale / 2)
        transform.scale(x: scale, y: -scale)

        for (path, colour) in [(mac(), NSColor.white), (phone(), mint)] {
            path.transform(using: transform)
            colour.setFill()
            path.fill()
        }
    }
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("could not produce PNG") }
    return png
}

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
