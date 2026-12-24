// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct MacBatteryTests {
    @Test func wireFormat() throws {
        let json = #"{"t":"mac_battery","level":64,"charging":true,"on_ac":true}"#
        let decoder = JSONDecoder()
        let battery = try #require(MacBattery(level: 64, charging: true, onAC: true))
        #expect(try decoder.decode(MacBattery.self, from: Data(json.utf8)) == battery)
        let encoded = try JSONEncoder().encode(battery)
        #expect(try decoder.decode(MacBattery.self, from: encoded) == battery)
        for invalid in [
            json.replacingOccurrences(of: "64", with: "101"),
            json.replacingOccurrences(of: "64", with: "64.5"),
            json.replacingOccurrences(of: "64", with: #""64""#),
            json.replacingOccurrences(of: "mac_battery", with: "battery"),
            json.replacingOccurrences(of: "on_ac", with: "ac"),
        ] {
            #expect(throws: DecodingError.self) {
                try decoder.decode(MacBattery.self, from: Data(invalid.utf8))
            }
        }
    }

    @Test func timeLeft() throws {
        let known = try #require(MacBattery(level: 64, charging: true, onAC: true, minutesLeft: 47))
        #expect(try JSONDecoder().decode(MacBattery.self, from: JSONEncoder().encode(known)) == known)
        #expect(MacBattery(level: 64, charging: true, onAC: true, minutesLeft: -1)?.minutesLeft == nil)
        #expect(MacBattery(level: 64, charging: false, onAC: false, minutesLeft: 300)?.minutesLeft == 300)
        // The estimate alone is not worth a message; learning it is, at once, and a new percent goes with the ping.
        let later = try #require(MacBattery(level: 64, charging: true, onAC: true, minutesLeft: 46))
        #expect(!later.isNews(after: known, withPing: true))
        #expect(try known.isNews(after: #require(MacBattery(level: 64, charging: true, onAC: true)), withPing: false))
        let fuller = try #require(MacBattery(level: 65, charging: true, onAC: true, minutesLeft: 46))
        #expect(!fuller.isNews(after: known, withPing: false) && fuller.isNews(after: known, withPing: true))
        #expect(try #require(MacBattery(level: 64, charging: false, onAC: false)).isNews(after: known, withPing: false))
    }
}
