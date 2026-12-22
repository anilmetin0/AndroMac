// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// One action button of a mirrored notification (PROTOCOL §5 `notification.actions`).
///
/// Every distinct list of actions becomes a registered `UNNotificationCategory`, so what the phone
/// sends is bounded here: at most `maxCount` actions, each title at most `maxTitle` characters.
public struct NotificationAction: Hashable, Codable, Sendable {
    /// The position in the phone's list, which is what `notification_action` sends back.
    public let index: Int
    public let title: String
    public let reply: Bool

    public static let maxCount = 3
    public static let maxTitle = 64

    public init(index: Int, title: String, reply: Bool) {
        self.index = index
        self.title = title
        self.reply = reply
    }

    /// The first `maxCount` actions with a title, clipped; anything malformed is skipped.
    public static func parse(_ raw: Any?) -> [NotificationAction] {
        guard let list = raw as? [[String: Any]] else { return [] }
        var actions: [NotificationAction] = []
        actions.reserveCapacity(min(maxCount, list.count))
        for (index, item) in list.enumerated() {
            guard let title = item["title"] as? String, !title.isEmpty else { continue }
            actions.append(NotificationAction(index: index, title: title.limited(to: maxTitle),
                                              reply: item["reply"] as? Bool ?? false))
            if actions.count == maxCount { break }
        }
        return actions
    }
}

/// Buttons laid out like words: as many on a line as fit, the rest on the next. One wider than the
/// line gets its own.
public enum ButtonLines {
    public static func split(_ widths: [Double], room: Double, gap: Double) -> [Range<Int>] {
        var lines: [Range<Int>] = []
        var used = 0.0
        for (index, width) in widths.enumerated() {
            if let line = lines.last, used + gap + width <= room {
                lines[lines.count - 1] = line.lowerBound..<(index + 1)
                used += gap + width
            } else {
                lines.append(index..<(index + 1))
                used = width
            }
        }
        return lines
    }
}
