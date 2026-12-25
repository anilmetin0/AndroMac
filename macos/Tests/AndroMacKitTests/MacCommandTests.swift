// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct MacCommandTests {
    @Test func readsWhatThePhoneSends() throws {
        #expect(MacCommand(["cmd": "volume", "value": 40]) == .volume(40))
        // Whole numbers arrive without a fraction, so this one goes through JSON as on the wire.
        let move = try JSONSerialization.jsonObject(with: Data(#"{"cmd":"move","x":3,"y":-1.5}"#.utf8))
        #expect(MacCommand(try #require(move as? [String: Any])) == .move(x: 3, y: -1.5))
        #expect(MacCommand(["cmd": "key", "key": "return"]) == .key(.return))
        #expect(MacCommand(["cmd": "lock"]) == .lock)
        #expect(MacCommand(["cmd": "watch", "on": true]) == .watch(true))
        #expect(MacCommand(["cmd": "watch", "on": true, "song": true]) == .watch(true, songOnly: true))
        #expect(MacCommand(["cmd": "media", "key": "next"]) == .media(.next))
        let seek = try JSONSerialization.jsonObject(with: Data(#"{"cmd":"seek","to":42}"#.utf8))
        #expect(MacCommand(try #require(seek as? [String: Any])) == .seek(to: 42))
        #expect(MacCommand(["cmd": "type", "delete": 2, "text": "ğ😀"]) == .type(delete: 2, text: "ğ😀"))
    }

    @Test func dropsWhatIsOutOfRangeOrUnknown() {
        let bad: [[String: Any]] = [
            [:], ["cmd": "shutdown"], ["cmd": "volume", "value": 101], ["cmd": "volume"],
            ["cmd": "move", "x": Double.nan, "y": 0], ["cmd": "move", "x": 1e9, "y": 0], ["cmd": "move", "x": 1],
            ["cmd": "key", "key": "power"], ["cmd": "hold"], ["cmd": "type", "delete": -1],
            ["cmd": "seek"], ["cmd": "seek", "to": -1], ["cmd": "seek", "to": 86401], ["cmd": "seek", "to": Double.nan],
            ["cmd": "seek", "to": Double.infinity], ["cmd": "seek", "to": "1\" & quit"], ["cmd": "media", "key": "stop"],
            ["cmd": "type", "text": String(repeating: "a", count: 2001)],
        ]
        for message in bad { #expect(MacCommand(message) == nil) }
    }

    @Test func everythingThatActsAsMouseOrKeyboardNeedsTheSwitch() {
        for cmd in [MacCommand.move(x: 0, y: 0), .scroll(x: 0, y: 0), .click(right: false), .hold(true), .key(.tab), .type(delete: 0, text: "a")] {
            #expect(cmd.needsPointer)
        }
        for cmd in [MacCommand.watch(true), .settings, .displayOff, .lock, .volume(1), .mute(true), .media(.play), .seek(to: 1)] { #expect(!cmd.needsPointer) }
    }
}
