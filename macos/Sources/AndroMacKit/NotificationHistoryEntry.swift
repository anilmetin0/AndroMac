// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

public struct NotificationHistoryEntry: Identifiable, Codable, Hashable, Sendable {
    public let id: String          // Source phone + StatusBarNotification.key
    public let app: String
    public let pkg: String
    public let title: String
    public let text: String
    public let date: Date
    /// The picture or avatar file in `images/`, when the phone sent one. Optional, so a
    /// history written before pictures still decodes.
    public let image: String?

    public let peer: String?
    public let notificationID: String?
    public let actions: [NotificationAction]?
    /// The chat's messages above this newest one, oldest first (PROTOCOL §5 `earlier`).
    public let earlier: [String]?

    /// Untrusted: at most nine texts, clipped, empty ones dropped.
    public static func earlier(_ raw: Any?) -> [String]? {
        let texts = (raw as? [Any] ?? []).suffix(9).compactMap { $0 as? String }
            .map { NotificationText.tidy($0.limited(to: 2048)) }.filter { !$0.isEmpty }
        return texts.isEmpty ? nil : texts
    }

    /// Every message, the newest last.
    public var allText: String { ((earlier ?? []) + [text]).joined(separator: "\n") }

    public var phoneID: String { notificationID ?? id }
    public func matchesBanner(id: String, peer: String) -> Bool {
        !id.isEmpty && !peer.isEmpty && self.peer == peer && phoneID == id
    }

    public var buttons: [NotificationAction] { actions ?? [] }

    public init(id: String, app: String, pkg: String, title: String, text: String, date: Date, image: String? = nil, peer: String? = nil, actions: [NotificationAction]? = nil, earlier: [String]? = nil) {
        self.id = peer.map { "\($0)/\(id)" } ?? id
        self.app = app; self.pkg = pkg
        self.title = title; self.text = text; self.date = date; self.image = image
        self.peer = peer; self.notificationID = peer == nil ? nil : id; self.actions = actions
        self.earlier = earlier
    }

    /// Build the final list before publishing it, retaining a picture reused by the new entry.
    package func prepending(to entries: [Self], limit: Int) -> (entries: [Self], droppedImages: Set<String>) {
        var updated = [self]
        updated.reserveCapacity(min(entries.count + 1, limit))
        var dropped = Set<String>()
        for old in entries {
            if old.id == id || updated.count == limit {
                if let image = old.image, image != self.image { dropped.insert(image) }
            } else {
                updated.append(old)
            }
        }
        return (updated, dropped)
    }
}
