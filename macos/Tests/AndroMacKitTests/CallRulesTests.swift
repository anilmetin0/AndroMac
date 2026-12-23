// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Foundation
import Testing

@Suite struct CallRulesTests {
    private let start = Date(timeIntervalSince1970: 1_000)

    @Test func answeredOnThePhoneStaysThereUntilBluetoothIsChosen() {
        var audio = CallAudio()
        let open1 = audio.opened(since: nil, at: start)                                   // the ringtone
        #expect(!open1)
        let open2 = audio.opened(since: start, at: start.addingTimeInterval(1)) // Android's own try
        #expect(!open2)
        let open3 = audio.opened(since: start, at: start.addingTimeInterval(3)) // the user's
        #expect(open3)
        audio.callEnded()
        let open4 = audio.opened(since: start, at: start.addingTimeInterval(1))
        #expect(!open4)
    }

    @Test func chosenLaterInTheCall() {
        var audio = CallAudio()
        let open5 = audio.opened(since: start, at: start.addingTimeInterval(60))
        #expect(open5)
    }

    @Test func answeredHereAndSentBack() {
        var audio = CallAudio()
        audio.useMac()
        let open6 = audio.opened(since: start, at: start.addingTimeInterval(1))
        #expect(open6)
        audio.usePhone(at: start.addingTimeInterval(10))
        let open7 = audio.opened(since: start, at: start.addingTimeInterval(11)) // crossed
        #expect(!open7)
        let open8 = audio.opened(since: start, at: start.addingTimeInterval(20))
        #expect(open8)
    }

    @Test func onlyNumbersAreDialed() {
        #expect(CallNumber.dialable("+90 (555) 010-20 30") == "+905550102030")
        #expect(CallNumber.dialable("112") == "112")
        for bad in ["", "+", "1", "*21*5550102030#", "*#06#", "555;ATD1", "٠٥٥٥", "5+55", String(repeating: "1", count: 21)] {
            #expect(CallNumber.dialable(bad) == nil, "\(bad)")
        }
    }
}
