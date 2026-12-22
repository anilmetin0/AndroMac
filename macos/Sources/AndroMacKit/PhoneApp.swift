// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// An app in the phone's launcher (PROTOCOL §5 `launcher_apps`), which the Mac can open in a window.
public struct PhoneApp: Identifiable, Hashable, Sendable {
    public let pkg: String
    public let label: String
    public var id: String { pkg }

    /// nil for anything that is not a package name. scrcpy reads a leading `+` or `?` as a command,
    /// and the name also ends up in a file path.
    public init?(pkg: String, label: String) {
        guard pkg.count <= 256, pkg.wholeMatch(of: /[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+/) != nil else { return nil }
        self.pkg = pkg
        self.label = label.isEmpty ? pkg : label.limited(to: 200)
    }

    /// The phone's list, sorted by name.
    public static func list(_ raw: [[String: Any]]) -> [PhoneApp] {
        var seen = Set<String>()
        return raw.prefix(2000).compactMap { item in
            guard let pkg = item["pkg"] as? String,
                  let app = PhoneApp(pkg: pkg, label: item["label"] as? String ?? ""),
                  seen.insert(pkg).inserted else { return nil }
            return app
        }
        .sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }
}
