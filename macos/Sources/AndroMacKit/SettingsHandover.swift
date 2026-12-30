// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// The Mac App Store edition runs in a sandbox, so macOS keeps its settings apart from those of the
/// edition from GitHub. Installed over each other, the new one knew no phone and told it so, and the phone
/// forgot this Mac. Each edition leaves its settings in the folder both can read; the other takes them over.
public enum SettingsHandover {

    /// Means something to one edition only: window places, the updater, a folder the sandbox was let into.
    static func isOwn(_ key: String) -> Bool {
        ["NS", "update", "scrcpy"].contains(where: key.hasPrefix)
            || ["receiveBookmark", "receivePath", "waitingFiles", "listenerPort"].contains(key)
    }

    /// Stays when the last phone is forgotten, so that the other edition forgets it too.
    public static let hadPhone = "hadPhone"

    public static func hasPhone(_ settings: [String: Any]) -> Bool {
        (settings["pairedDevices"] as? Data).flatMap { try? JSONDecoder().decode([PairedDevice].self, from: $0) }?.isEmpty == false
    }

    public static func write(_ settings: [String: Any], edition: String, to file: URL) throws {
        var kept = settings.filter { !isOwn($0.key) }
        if hasPhone(kept) { kept[hadPhone] = true }
        try PropertyListSerialization.data(fromPropertyList: ["edition": edition, "settings": kept], format: .binary, options: 0)
            .write(to: file, options: .atomic)
    }

    /// The settings `edition` goes on with, or nil when it was the last one here itself. An edition
    /// that never had a phone is left alone: only trying it out must not cost the other its pairing.
    public static func read(_ file: URL, for edition: String, now: [String: Any]) -> [String: Any]? {
        guard let data = try? Data(contentsOf: file),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let last = plist["edition"] as? String, last != edition,
              let settings = plist["settings"] as? [String: Any],
              hasPhone(settings) || settings[hadPhone] as? Bool == true
        else { return nil }
        return settings.filter { !isOwn($0.key) }.merging(now.filter { isOwn($0.key) }) { $1 }
    }
}
