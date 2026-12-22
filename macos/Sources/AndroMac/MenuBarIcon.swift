// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AppKit

/// The app icon's drawing at menu bar size: a phone in front of a Mac, on an 18 x 16 point grid.
///
/// The two devices are kept in EVERY state; only the phone changes. Turning into a battery icon
/// while connected made the app lose its identity: the user could no longer tell which menu bar
/// icon was this app. The battery detail lives in the panel and, optionally, in the percentage text.
@MainActor
enum MenuBarIcon {
    enum State { case off, waiting, connected, charging }

    static let off = image(fill: 0, slashed: true)
    /// From an empty phone, waiting for one, to a full phone, connected.
    static let phone = [0, 1.5, 3, 5, 7].map { image(fill: $0) }
    static var full: Int { phone.count - 1 }

    private static func image(fill: CGFloat, slashed: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 16), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            NSColor.black.set()
            let line = CGMutablePath()
            line.move(to: CGPoint(x: 2, y: 15))
            line.addLine(to: CGPoint(x: 16, y: 1))
            func slash(_ width: CGFloat) -> CGPath {
                line.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1)
            }
            if slashed {
                context.addPath(slash(1.5))
                context.fillPath()
                leaveOut(slash(4), in: rect, context)
            }

            let phone = NSRect(x: 12.5, y: 5, width: 4.5, height: 9)
            NSBezierPath(roundedRect: phone.insetBy(dx: 0.5, dy: 0.5), xRadius: 1, yRadius: 1).stroke()
            NSRect(x: phone.minX + 1, y: phone.maxY - 1 - fill, width: phone.width - 2, height: fill).fill()

            // Wider for the Mac: a narrower gap left crumbs of its corners.
            if slashed { leaveOut(slash(8.5), in: rect, context) }
            leaveOut(CGPath(rect: NSRect(x: phone.minX - 1, y: phone.minY - 1, width: 6.5, height: 12), transform: nil),
                     in: rect, context)
            let screen = NSBezierPath(roundedRect: NSRect(x: 2.75, y: 2.75, width: 12.5, height: 8), xRadius: 1.75, yRadius: 1.75)
            screen.lineWidth = 1.5
            screen.stroke()
            NSBezierPath(roundedRect: NSRect(x: 1, y: 12.5, width: 16, height: 1.5), xRadius: 0.75, yRadius: 0.75).fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Everything drawn from here on stays outside `path`.
    private static func leaveOut(_ path: CGPath, in rect: NSRect, _ context: CGContext) {
        context.addRect(rect)
        context.addPath(path)
        context.clip(using: .evenOdd)
    }
}
