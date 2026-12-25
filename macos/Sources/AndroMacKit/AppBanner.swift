// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// A notification shown under the phone app's own name. macOS takes the name and the icon from the
/// program that posts it, so each phone app gets a small helper (BannerHelper/main.swift), as Chrome
/// gives one to each web app. This file is compiled into both.
public struct AppBanner: Codable, Sendable, Equatable {
    public struct Button: Codable, Sendable, Equatable {
        public enum Kind: String, Codable, Sendable { case plain, reply, delete }
        public let id: String
        public let title: String
        public let kind: Kind

        public init(id: String, title: String, kind: Kind = .plain) {
            self.id = id
            self.title = title
            self.kind = kind
        }
    }

    public let id: String
    public let title: String
    public let body: String
    public let thread: String
    /// The sound's file name; empty is the system's own, nil is none.
    public let sound: String?
    /// Into the list only, without a banner.
    public let quiet: Bool
    /// A file the notification may keep.
    public let picture: String?
    public let category: String
    public let buttons: [Button]
    /// The label of the reply field's button.
    public let send: String
    /// What AndroMac needs to know about the notification when it is answered, sealed (`BannerTicket`).
    public let ticket: String

    public init(id: String, title: String, body: String, thread: String, sound: String?, quiet: Bool,
                picture: String?, category: String, buttons: [Button], send: String, ticket: String) {
        self.id = id
        self.title = title
        self.body = body
        self.thread = thread
        self.sound = sound
        self.quiet = quiet
        self.picture = picture
        self.category = category
        self.buttons = buttons
        self.send = send
        self.ticket = ticket
    }

    /// What the helper reads from its standard input, a JSON list of these.
    public enum Command: Codable, Sendable, Equatable {
        case show(AppBanner)
        case remove(String)
        case removeAll
        /// macOS asks the user whether this app may notify.
        case ask
    }

    /// How the helper ends.
    public enum Outcome: Int32, Sendable { case done = 0, refused = 3, notAsked = 4 }

    /// The helper's own identifier; nil for anything that is not an Android package name. A bundle
    /// identifier has no underscore, and a package name no hyphen.
    public static func bundleID(for pkg: String) -> String? {
        guard pkg.utf8.count <= 200, pkg.contains("."), !pkg.hasPrefix("."), !pkg.contains(".."),
              pkg.unicodeScalars.allSatisfy({ $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || $0 == "." || $0 == "_") })
        else { return nil }
        return "dev.andromac.banner." + pkg.replacingOccurrences(of: "_", with: "-")
    }

    /// The app's label as a file name, which is where macOS reads the name it shows.
    public static func fileName(for label: String) -> String? {
        let name = String(label.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && !"/:\\".unicodeScalars.contains($0) })
            .trimmingCharacters(in: CharacterSet(charactersIn: ".").union(.whitespaces))
        return name.isEmpty ? nil : String(name.prefix(48))
    }
}
