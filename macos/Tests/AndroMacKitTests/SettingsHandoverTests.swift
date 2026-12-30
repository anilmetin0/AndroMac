// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct SettingsHandoverTests {
    private let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private let phones = Data(#"[{"key":"BA==","name":"Phone","pairedAt":0}]"#.utf8)

    @Test func theOtherEditionGoesOnWithThePhonesAndSettings() throws {
        defer { try? FileManager.default.removeItem(at: file) }
        try SettingsHandover.write(["pairedDevices": phones, "colorIcons": false, "listenerPort": 1, "updateBeta": true],
                                   edition: "github", to: file)
        #expect(SettingsHandover.read(file, for: "github", now: [:]) == nil)
        let taken = try #require(SettingsHandover.read(file, for: "appstore", now: ["listenerPort": 2, "muteEnd": 5.0]))
        #expect(taken["pairedDevices"] as? Data == phones)
        #expect(taken["colorIcons"] as? Bool == false)
        #expect(taken["listenerPort"] as? Int == 2)
        #expect(taken["updateBeta"] == nil && taken["muteEnd"] == nil)
    }

    @Test func aPhoneForgottenInOneIsForgottenInTheOther() throws {
        defer { try? FileManager.default.removeItem(at: file) }
        try SettingsHandover.write(["pairedDevices": Data("[]".utf8), SettingsHandover.hadPhone: true], edition: "appstore", to: file)
        let taken = try #require(SettingsHandover.read(file, for: "github", now: ["pairedDevices": phones]))
        #expect(!SettingsHandover.hasPhone(taken))
    }

    @Test func anEditionWithoutAPhoneTakesNothingAway() throws {
        defer { try? FileManager.default.removeItem(at: file) }
        for none in [["pairedDevices": Data("[]".utf8)], [:]] {
            try SettingsHandover.write(none, edition: "appstore", to: file)
            #expect(SettingsHandover.read(file, for: "github", now: ["pairedDevices": phones]) == nil)
        }
        #expect(SettingsHandover.read(file.appending(path: "none"), for: "github", now: [:]) == nil)
    }
}
