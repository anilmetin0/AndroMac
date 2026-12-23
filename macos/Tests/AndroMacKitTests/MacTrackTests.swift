// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Testing

struct MacTrackTests {
    @Test func readsWhatThePlayerAnnounces() {
        let track = MacTrack(["Name": "Sunlight", "Artist": "Hozier", "Player State": "Playing"])
        #expect(track?.title == "Sunlight")
        #expect(track?.artist == "Hozier")
        #expect(track?.playing == true)
        #expect(MacTrack(["Name": "Podcast", "Player State": "Paused"])?.playing == false)
    }

    @Test func aStoppedPlayerHasNoTrack() {
        #expect(MacTrack(["Name": "Sunlight", "Player State": "Stopped"]) == nil)
        #expect(MacTrack(["Player State": "Playing"]) == nil)
        #expect(MacTrack(nil) == nil)
    }
}
