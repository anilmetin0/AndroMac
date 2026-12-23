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
        /// nil while the phone is away or its battery is not shared.
        public var level: Int?
        public var charging: Bool
        public var connected: Bool

        public init(id: String, name: String, level: Int?, charging: Bool, connected: Bool) {
            self.id = id
            self.name = name
            self.level = level
            self.charging = charging
            self.connected = connected
        }
    }

    public var phones: [Phone]
    public init(phones: [Phone]) { self.phones = phones }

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
