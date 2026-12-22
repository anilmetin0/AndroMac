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
}
