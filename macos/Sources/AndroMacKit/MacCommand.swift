// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// One `mac_control` message from a phone (PROTOCOL §5). Untrusted: anything out of range or
/// unknown is no command at all.
public enum MacCommand: Equatable, Sendable {
    /// `songOnly` for a widget: told when the song changes, not at every step of the volume.
    case watch(Bool, songOnly: Bool = false), settings, displayOff, lock
    case volume(Int), mute(Bool)
    case media(MediaKey), seek(to: Double)
    case move(x: Double, y: Double), scroll(x: Double, y: Double)
    case click(right: Bool), hold(Bool)
    case key(Key), type(delete: Int, text: String)

    public enum MediaKey: String, Sendable { case play, next, previous, shuffle, `repeat` }
    public enum Key: String, Sendable { case escape, tab, left, up, down, right, delete, `return` }

    /// These act as this Mac's own mouse and keyboard, so they need the user's explicit yes here.
    /// A media key does only when the player itself takes no commands (MacControl).
    public var needsPointer: Bool {
        switch self {
        case .move, .scroll, .click, .hold, .key, .type: true
        case .watch, .settings, .displayOff, .lock, .volume, .mute, .media, .seek: false
        }
    }

    public init?(_ message: [String: Any]) {
        func distance(_ key: String) -> Double? {
            guard let value = message[key] as? Double, value.isFinite, abs(value) <= 2000 else { return nil }
            return value
        }
        switch message["cmd"] as? String {
        case "watch": self = .watch(message["on"] as? Bool ?? false, songOnly: message["song"] as? Bool ?? false)
        case "settings": self = .settings
        case "display_off": self = .displayOff
        case "lock": self = .lock
        case "volume":
            guard let value = message["value"] as? Int, (0...100).contains(value) else { return nil }
            self = .volume(value)
        case "mute":
            guard let on = message["on"] as? Bool else { return nil }
            self = .mute(on)
        case "media":
            guard let key = (message["key"] as? String).flatMap(MediaKey.init) else { return nil }
            self = .media(key)
        case "seek":
            guard let to = message["to"] as? Double, (0...86400).contains(to) else { return nil }
            self = .seek(to: to)
        case "move":
            guard let x = distance("x"), let y = distance("y") else { return nil }
            self = .move(x: x, y: y)
        case "scroll":
            guard let x = distance("x"), let y = distance("y") else { return nil }
            self = .scroll(x: x, y: y)
        case "click": self = .click(right: message["right"] as? Bool ?? false)
        case "hold":
            guard let down = message["down"] as? Bool else { return nil }
            self = .hold(down)
        case "key":
            guard let key = (message["key"] as? String).flatMap(Key.init) else { return nil }
            self = .key(key)
        case "type":
            let delete = message["delete"] as? Int ?? 0, text = message["text"] as? String ?? ""
            guard (0...2000).contains(delete), text.utf16.count <= 2000 else { return nil }
            self = .type(delete: delete, text: text)
        default: return nil
        }
    }
}
