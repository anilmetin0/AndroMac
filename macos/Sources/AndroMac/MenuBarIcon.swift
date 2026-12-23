// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AppKit

/// The app icon's drawing at menu bar size: a phone in front of a Mac, on an 18 x 16 point grid.
///
/// The two devices are kept in EVERY state; only the phone changes. Turning into a battery icon
/// while connected made the app lose its identity: the user could no longer tell which menu bar
/// icon was this app. The phone's screen is as full as its battery; the exact number is in the panel
/// and, optionally, beside the icon.
@MainActor
enum MenuBarIcon {
    enum State { case off, waiting, connected, charging }

    static let off = image(fill: 0, slashed: true)
    /// From an empty phone, waiting for one, to a full one.
    static let phone = [0, 1.25, 2.5, 3.5, 4.75, 5.75].map { image(fill: $0) }
    static var full: Int { phone.count - 1 }

    /// How full the phone is drawn for a battery level; one that is there is never drawn empty.
    static func fill(for level: Int?) -> Int {
        guard let level else { return full }
        return min(max(Int((Double(level) / 100 * Double(full)).rounded()), 1), full)
    }

    private static func image(fill: CGFloat, slashed: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: 21, height: 16), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            NSColor.black.set()
            if slashed {
                let line = CGMutablePath()
                line.move(to: CGPoint(x: 2.5, y: 15.25))
                line.addLine(to: CGPoint(x: 17.5, y: 0.75))
                func slash(_ width: CGFloat) -> CGPath {
                    line.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1)
                }
                context.addPath(slash(1.5))
                context.fillPath()
                // Everything drawn from here on stays clear of it.
                context.addRect(rect)
                context.addPath(slash(3.5))
                context.clip(using: .evenOdd)
            }

            let phone = NSRect(x: 14, y: 5.25, width: 6.5, height: 9.25)
            let body = NSBezierPath(roundedRect: phone.insetBy(dx: 0.625, dy: 0.625), xRadius: 1.5, yRadius: 1.5)
            body.lineWidth = 1.25
            body.stroke()
            NSBezierPath(roundedRect: NSRect(x: phone.minX + 1.75, y: phone.maxY - 1.75 - fill, width: phone.width - 3.5, height: fill),
                         xRadius: 0.5, yRadius: 0.5).fill()

            // The Mac behind it: its lines end round, one gap away from the phone, rather than cut off.
            let end = phone.minX - 2
            let screen = NSBezierPath()
            // Beside the slash only whole strokes are left, no crumbs of them.
            screen.move(to: NSPoint(x: slashed ? 4.25 : end, y: 10.75))
            screen.appendArc(from: NSPoint(x: 2.25, y: 10.75), to: NSPoint(x: 2.25, y: 1.25), radius: 2)
            screen.appendArc(from: NSPoint(x: 2.25, y: 1.25), to: NSPoint(x: 16.25, y: 1.25), radius: 2)
            screen.appendArc(from: NSPoint(x: 16.25, y: 1.25), to: NSPoint(x: 16.25, y: 3.25), radius: 2)
            screen.move(to: NSPoint(x: slashed ? 8 : 1.25, y: 13.75))
            screen.line(to: NSPoint(x: end, y: 13.75))
            screen.lineWidth = 1.5
            screen.lineCapStyle = .round
            screen.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
