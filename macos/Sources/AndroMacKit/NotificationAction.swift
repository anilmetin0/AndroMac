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
    /// It deletes what the notification is about, such as a mail.
    public let deletes: Bool
    /// What it does to a call; nil for every other button.
    public let call: Call?
    public enum Call: String, Codable, Sendable { case end, answer }

    public static let maxCount = 3
    public static let maxTitle = 64

    public init(index: Int, title: String, reply: Bool, deletes: Bool = false, call: Call? = nil) {
        self.index = index
        self.title = title
        self.reply = reply
        self.deletes = deletes
        self.call = call
    }

    /// A history written before `deletes` and `call` has neither.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(index: try values.decode(Int.self, forKey: .index),
                  title: try values.decode(String.self, forKey: .title),
                  reply: try values.decode(Bool.self, forKey: .reply),
                  deletes: try values.decodeIfPresent(Bool.self, forKey: .deletes) ?? false,
                  call: try values.decodeIfPresent(Call.self, forKey: .call))
    }

    /// The first `maxCount` actions with a title, clipped; anything malformed is skipped. In Mail's
    /// order: replying first, deleting last, the phone's own order between them. The first is what
    /// a card offers in one click, and Gmail puts Delete there.
    public static func parse(_ raw: Any?) -> [NotificationAction] {
        guard let list = raw as? [[String: Any]] else { return [] }
        var actions: [NotificationAction] = []
        actions.reserveCapacity(min(maxCount, list.count))
        for (index, item) in list.enumerated() {
            guard let title = item["title"] as? String, !title.isEmpty else { continue }
            actions.append(NotificationAction(index: index, title: title.limited(to: maxTitle),
                                              reply: item["reply"] as? Bool ?? false,
                                              deletes: item["deletes"] as? Bool ?? false,
                                              call: (item["call"] as? String).flatMap(Call.init)))
            if actions.count == maxCount { break }
        }
        return actions.filter(\.reply) + actions.filter { !$0.reply && !$0.deletes } + actions.filter { !$0.reply && $0.deletes }
    }

    /// What one click on the notification itself may do: never deleting, which needs a look first. Nor
    /// one side of a question ("Approve" or "Cancel" a sign-in): both answers are shown, or neither.
    public static func oneClick(_ actions: [NotificationAction]) -> NotificationAction? {
        actions.contains(where: \.declines) ? nil : actions.first { !$0.deletes }
    }

    /// Android does not say which button turns something down, so its title does.
    var declines: Bool {
        call == .end || (!reply && title.range(of: Self.declining, options: [.regularExpression, .caseInsensitive]) != nil)
    }
    private static let declining = #"^\s*(vazge[çc]|[iİı]ptal|reddet|hay[ıiIİ]r|kapat|yoksay|onaylama|[iİı]z[iİı]n verme|[şs][iİı]md[iİı] de[ğg][iİı]l|cancel|decline|deny|reject|dismiss|ignore|no|not now|don['’]t allow)(\s|$)"#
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
