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

    @Test func readsHowLongItIsFromEitherPlayer() {
        #expect(MacTrack(["Name": "Sunlight", "Player State": "Playing", "Total Time": 212_500])?.duration == 212.5)
        #expect(MacTrack(["Name": "Sunlight", "Player State": "Playing", "Duration": 212_500])?.duration == 212.5)
        for length in [0, -1, 90_000_000, "long", nil] as [Any?] {
            #expect(MacTrack(["Name": "Radio", "Player State": "Playing", "Total Time": length as Any])?.duration == nil)
        }
    }

    @Test func aPauseWithoutANameIsAboutTheLastSong() {
        let last = MacTrack(["Name": "Sunlight", "Artist": "Hozier", "Player State": "Playing", "Total Time": 200_000])
        let paused = MacTrack(["Player State": "Paused"], after: last)
        #expect(paused?.title == "Sunlight")
        #expect(paused?.duration == 200)
        #expect(paused?.playing == false)
        #expect(MacTrack(["Player State": "Stopped"], after: last) == nil)
    }

    @Test func theSameSongKeepsItsCover() {
        func song(_ name: String, _ state: String) -> MacTrack? { MacTrack(["Name": name, "Artist": "Hozier", "Player State": state]) }
        #expect(song("Sunlight", "Playing")!.sameSong(as: song("Sunlight", "Paused")!))
        #expect(!song("Sunlight", "Playing")!.sameSong(as: song("Shrike", "Playing")!))
    }

    @Test func aStoppedPlayerHasNoTrack() {
        #expect(MacTrack(["Name": "Sunlight", "Player State": "Stopped"]) == nil)
        #expect(MacTrack(["Player State": "Playing"]) == nil)
        #expect(MacTrack(nil) == nil)
    }

    @Test func repeatGoesRoundAsInThePlayer() {
        typealias Repeat = MacTrack.Order.Repeat
        #expect([Repeat.off, .all, .one].map { $0.next(one: true) } == [.all, .one, .off])
        #expect([Repeat.off, .all].map { $0.next(one: false) } == [.all, .off])
    }
}
