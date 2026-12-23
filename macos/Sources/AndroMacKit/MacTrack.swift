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

    /// The player's bundle identifier, by the name of its announcement.
    public static let players = ["com.apple.Music.playerInfo": "com.apple.Music",
                                 "com.spotify.client.PlaybackStateChanged": "com.spotify.client"]

    /// nil once the player has stopped.
    public init?(_ info: [AnyHashable: Any]?) {
        guard let title = info?["Name"] as? String, !title.isEmpty,
              let state = info?["Player State"] as? String, state == "Playing" || state == "Paused" else { return nil }
        self.title = String(title.prefix(200))
        artist = String((info?["Artist"] as? String ?? "").prefix(200))
        playing = state == "Playing"
    }
}
