// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// What the desktop widget shows. The app writes it into the app group's folder when it changes,
/// and the widget, which runs in a sandbox of its own, reads it. Compiled into both.
public struct PhoneSnapshot: Codable, Equatable, Sendable {
    public struct Phone: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        /// Of a phone that is away, what it had last. Nil while its battery is not shared.
        public var level: Int?
        public var charging: Bool
        public var connected: Bool
        /// When it will be charged; nil without an estimate. Optional like every later field: after an
        /// update the old widget may read the new file, and the new one the old file.
        public var fullAt: Date?
        /// Only of a phone that is away: a connected one would change it all the time.
        public var lastSeen: Date?

        public init(id: String, name: String, level: Int?, charging: Bool, connected: Bool, fullAt: Date? = nil, lastSeen: Date? = nil) {
            self.id = id
            self.name = name
            self.level = level
            self.charging = charging
            self.connected = connected
            self.fullAt = fullAt
            self.lastSeen = lastSeen
        }
    }

    public var phones: [Phone]
    /// There are notifications not looked at yet. Not how many: every new one would cost a reload of
    /// the widget, and macOS allows a few dozen a day. The file is not encrypted either.
    public var news: Bool?

    public init(phones: [Phone], news: Bool? = nil) {
        self.phones = phones
        self.news = news
    }

    /// When a phone will be full. The phone's estimate moves a little each time, and only a move of
    /// five minutes is worth a reload.
    public static func fullAt(minutesLeft: Int, last: Date?, now: Date = Date()) -> Date {
        let date = now.addingTimeInterval(Double(minutesLeft) * 60)
        return last.flatMap { abs($0.timeIntervalSince(date)) < 300 ? $0 : nil } ?? date
    }

    public static let widgetKind = "phones"

    /// The pages the widget opens. Any website can open such a link too, so one only ever shows a page.
    public enum Page: String, CaseIterable, Sendable {
        case phone, messages, notifications, clipboard, apps

        public var url: URL { URL(string: "andromac://\(rawValue)")! }

        public init?(url: URL) {
            guard url.scheme?.lowercased() == "andromac", let page = Page(rawValue: url.host() ?? "") else { return nil }
            self = page
        }
    }
    /// A group with the team's prefix needs no profile, and macOS does not ask about it.
    public static let group = "4FHPU4QAXA.dev.andromac"

    private static var file: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appending(path: "phones.json")
    }

    public static func read() -> PhoneSnapshot? {
        file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(PhoneSnapshot.self, from: $0) }
    }

    public func write() throws {
        guard let file = Self.file else { return }
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
    }
}
