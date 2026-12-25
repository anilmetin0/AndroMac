// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

/// The phone's `SharedSettingTest` checks the same rules.
struct SharedSettingTests {
    private func state(_ on: Bool, _ at: Int64) -> SettingState { SettingState(on: on, changed: at) }

    @Test func theNewerChangeCountsOnBothSides() {
        #expect(state(true, 5).merged(with: state(false, 9)) == state(false, 9))
        #expect(state(false, 9).merged(with: state(true, 5)) == state(false, 9))
        #expect(state(false, 5).merged(with: state(true, 9)) == state(true, 9))
    }

    @Test func offSettlesATie() {
        #expect(state(true, 0).merged(with: state(false, 0)) == state(false, 0))
        #expect(state(false, 0).merged(with: state(true, 0)) == state(false, 0))
    }

    @Test func aChangeByHandWinsOverAClockThatIsAhead() {
        let mine = state(false, 9_000).moved(to: true, now: 2_000)
        #expect(state(false, 9_000).merged(with: mine) == mine)
    }

    @Test func remoteAccessIsTheOneThatStartsOff() {
        #expect(SharedSetting.allCases.filter { !$0.byDefault } == [.remote])
        #expect(SharedSetting(rawValue: "files") == .files && SharedSetting(rawValue: "remote") == .remote)
    }

    @Test func readsOnlyWhatItKnows() throws {
        func read(_ json: String) throws -> SettingState? {
            SettingState(try JSONSerialization.jsonObject(with: Data(json.utf8)))
        }
        #expect(try read(#"{"on":false,"ts":1766600000000}"#) == state(false, 1_766_600_000_000))
        for bad in [#"{"on":1,"ts":true}"#, #"{"on":true}"#, #"{"on":true,"ts":-1}"#, #"{"on":true,"ts":"5"}"#, #"{"on":true,"ts":9223372036854775807}"#, "[]"] {
            #expect(try read(bad) == nil, "\(bad)")
        }
    }
}
