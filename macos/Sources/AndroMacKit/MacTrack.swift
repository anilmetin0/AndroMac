// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// What Music or Spotify plays on this Mac, from the announcement each makes when it changes.
/// Other players make none, and macOS keeps what they play to itself.
public struct MacTrack: Equatable, Sendable {
    public let title: String
    public let artist: String
    public let playing: Bool
    /// Seconds; nil for a stream, which has no end.
    public let duration: Double?

    /// How the player goes on after this song. Spotify repeats all or nothing.
    public struct Order: Equatable, Sendable {
        public enum Repeat: String, Sendable {
            case off, all, one
            /// The next one a press on the button gives, as in Music.
            public func next(one: Bool) -> Repeat { switch self { case .off: .all; case .all: one ? .one : .off; case .one: .off } }
        }
        public var shuffle: Bool
        public var repeats: Repeat
        public init(shuffle: Bool, repeats: Repeat) { (self.shuffle, self.repeats) = (shuffle, repeats) }
    }

    /// The player's bundle identifier, by the name of its announcement.
    public static let players = ["com.apple.Music.playerInfo": "com.apple.Music",
                                 "com.spotify.client.PlaybackStateChanged": "com.spotify.client"]

    public func sameSong(as other: MacTrack) -> Bool { title == other.title && artist == other.artist }

    /// nil once the player has stopped. Music may name the song only as it starts: a pause after that
    /// is about `last`, the one the same player announced before.
    public init?(_ info: [AnyHashable: Any]?, after last: MacTrack? = nil) {
        guard let state = info?["Player State"] as? String, state == "Playing" || state == "Paused" else { return nil }
        playing = state == "Playing"
        guard let title = info?["Name"] as? String, !title.isEmpty else {
            guard let last else { return nil }
            (self.title, artist, duration) = (last.title, last.artist, last.duration)
            return
        }
        self.title = String(title.prefix(200))
        artist = String((info?["Artist"] as? String ?? "").prefix(200))
        // Music's name for it, then Spotify's; both in milliseconds.
        let length = ((info?["Total Time"] ?? info?["Duration"]) as? NSNumber)?.doubleValue ?? 0
        duration = (1...86_400_000).contains(length) ? length / 1000 : nil
    }
}
