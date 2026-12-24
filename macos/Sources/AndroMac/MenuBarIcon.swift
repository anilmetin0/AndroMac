// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AppKit
import SwiftUI

/// The app icon's drawing at menu bar size: a phone in front of a Mac, on a 22 x 16 point grid.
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
    static let phone = [0, 2, 4, 6, 8, 10].map { image(fill: $0) }
    /// The same with a bolt on the phone, as macOS marks its own battery while it charges.
    static let charging = [0, 2, 4, 6, 8, 10].map { image(fill: $0, bolt: true) }
    static var full: Int { phone.count - 1 }

    /// How full the phone is drawn for a battery level; one that is there is never drawn empty.
    static func fill(for level: Int?) -> Int {
        guard let level else { return full }
        return min(max(Int((Double(level) / 100 * Double(full)).rounded()), 1), full)
    }

    private static func image(fill: CGFloat, slashed: Bool = false, bolt: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 16), flipped: true) { rect in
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

            // Solid, as macOS draws its own battery: full strength up to the level, faint above it.
            // An outline with a bar inside left both too thin to read at this size.
            let phone = NSRect(x: 14.5, y: 5, width: 6.5, height: 10)
            let body = NSBezierPath(cgPath: RoundedRectangle(cornerRadius: 1.75, style: .continuous).path(in: phone).cgPath)
            NSColor.black.withAlphaComponent(0.4).setFill()
            body.fill()
            NSGraphicsContext.saveGraphicsState()
            body.addClip()
            NSColor.black.setFill()
            NSRect(x: phone.minX, y: phone.maxY - fill, width: phone.width, height: fill).fill()
            NSGraphicsContext.restoreGraphicsState()
            if bolt {
                // Cut out of the level and solid above it, so it stands out however full the phone is.
                let shape = Self.bolt(in: NSRect(x: phone.midX - 2.4, y: phone.midY - 3.75, width: 4.8, height: 7.5))
                context.setBlendMode(.clear)
                shape.fill()
                context.setBlendMode(.normal)
                NSGraphicsContext.saveGraphicsState()
                NSRect(x: 0, y: 0, width: rect.width, height: phone.maxY - fill).clip()
                NSColor.black.setFill()
                shape.fill()
                NSGraphicsContext.restoreGraphicsState()
            }

            // The Mac behind it: its lines end round, one gap away from the phone, rather than cut off.
            let end = phone.minX - 2.25
            let screen = NSBezierPath()
            // Beside the slash only whole strokes are left, no crumbs of them.
            screen.move(to: slashed ? NSPoint(x: 2.25, y: 10) : NSPoint(x: end, y: 11.25))
            if !slashed { screen.appendArc(from: NSPoint(x: 2.25, y: 11.25), to: NSPoint(x: 2.25, y: 1.25), radius: 2) }
            screen.appendArc(from: NSPoint(x: 2.25, y: 1.25), to: NSPoint(x: 17, y: 1.25), radius: 2)
            if !slashed { screen.appendArc(from: NSPoint(x: 17, y: 1.25), to: NSPoint(x: 17, y: 3), radius: 1.75) }
            screen.move(to: NSPoint(x: slashed ? 8 : 1.25, y: 14.25))
            screen.line(to: NSPoint(x: end, y: 14.25))
            screen.lineWidth = 1.5
            screen.lineCapStyle = .round
            screen.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func bolt(in rect: NSRect) -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: rect.minX + 0.62 * rect.width, y: rect.minY))
        for (x, y) in [(0, 0.57), (0.44, 0.57), (0.36, 1), (1, 0.41), (0.56, 0.41)] as [(CGFloat, CGFloat)] {
            path.line(to: NSPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height))
        }
        path.close()
        return path
    }
}
