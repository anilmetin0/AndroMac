// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

/// The phone's `MacBatteryTest` checks the same rule for the Mac's battery.
struct KeptBatteryTests {
    @Test func theEstimateRunsOnWhileThePhoneIsAwayAndEnds() {
        let then = Date(timeIntervalSince1970: 1_000_000)
        let kept = KeptBattery(level: 41, charging: false, minutesLeft: 90, date: then)
        #expect(kept.minutesLeft(at: then) == 90)
        #expect(kept.minutesLeft(at: then.addingTimeInterval(30 * 60)) == 60)
        #expect(kept.minutesLeft(at: then.addingTimeInterval(90 * 60)) == nil)
        #expect(kept.minutesLeft(at: then.addingTimeInterval(-600)) == 90)      // a clock set back
        #expect(KeptBattery(level: 41, charging: false, minutesLeft: nil).minutesLeft(at: then) == nil)
    }

    @Test func aPhoneSavedBeforeLoadsWithoutOne() throws {
        let old = #"{"key":"BA==","name":"Phone","pairedAt":0}"#
        #expect(try JSONDecoder().decode(PairedDevice.self, from: Data(old.utf8)).lastBattery == nil)
    }
}
