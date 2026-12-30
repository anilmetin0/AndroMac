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

    @Test func bluetoothPressedOnThePhone() {
        var audio = CallAudio()
        let pressed = audio.chosen(at: start)
        #expect(pressed && audio.wanted)
        audio.usePhone(at: start.addingTimeInterval(10))
        let byItself = audio.chosen(at: start.addingTimeInterval(11))
        #expect(!byItself && !audio.wanted)
        let again = audio.chosen(at: start.addingTimeInterval(15))
        #expect(again)
    }

    private func matching(_ name: String, _ phones: [(id: String, name: String)], connected: Int = 2, inCall: Set<String> = []) -> [String] {
        phones.map(\.id).filter { CallPhone.matches($0, name: name, phones: phones, connected: connected, inCall: inCall) }
    }

    @Test func aCallBelongsToThePhoneBluetoothNames() {
        let phones = [(id: "a", name: "Pixel"), (id: "b", name: "Galaxy A55")]
        #expect(matching("Pixel", phones) == ["a"])
        // Its own call, or none yet; another phone's does not make it that one's.
        #expect(matching("Pixel", phones, inCall: ["a", "b"]) == ["a"] && matching("Pixel", phones, inCall: ["b"]) == ["a"])
        // Only the other one is connected to AndroMac.
        #expect(matching("Pixel", phones, connected: 1) == ["a"])
        // A name of its own for Bluetooth.
        #expect(matching("My phone", [(id: "a", name: "Pixel")], connected: 1) == ["a"])
        #expect(matching("My phone", phones).isEmpty)
    }

    @Test func ofTwoPhonesWithOneNameItIsTheOneInACall() {
        let twins = [(id: "a", name: "Galaxy A55"), (id: "b", name: "Galaxy A55")]
        #expect(matching("Galaxy A55", twins) == ["a", "b"])
        #expect(matching("Galaxy A55", twins, inCall: ["b"]) == ["b"])
        #expect(matching("Galaxy A55", twins, inCall: ["a", "b"]).isEmpty)
    }

    @Test func onlyNumbersAreDialed() {
        #expect(CallNumber.dialable("+90 (555) 010-20 30") == "+905550102030")
        #expect(CallNumber.dialable("112") == "112")
        for bad in ["", "+", "1", "*21*5550102030#", "*#06#", "555;ATD1", "٠٥٥٥", "5+55", String(repeating: "1", count: 21)] {
            #expect(CallNumber.dialable(bad) == nil, "\(bad)")
        }
    }

    @Test func aCallTakesTheChosenDevicesWhileTheyAreThere() {
        func pair(_ microphone: String?, _ speaker: String?, buds: Bool = true, mac: (UInt32, UInt32) = (1, 2)) -> [UInt32]? {
            CallDevicePair(microphone: microphone, speaker: speaker, microphones: buds ? ["own": 1, "buds": 3] : ["own": 1],
                           speakers: buds ? ["own": 2, "buds": 4] : ["own": 2], mac: (mac.0, mac.1)).map { [$0.microphone, $0.speaker] }
        }
        #expect(pair(nil, nil) == nil)
        #expect(pair("buds", "buds") == [3, 4])
        #expect(pair(nil, "buds") == [1, 4])
        #expect(pair("own", nil, mac: (3, 4)) == [1, 4])        // the other side goes with the Mac
        #expect(pair("buds", "own", buds: false) == [1, 2])     // unplugged: the Mac's own
        #expect(pair("buds", "buds", buds: false) == nil)
    }

    @Test func aLinkOnlyFillsInANumber() throws {
        for (link, number) in ["tel:+90-555-010-20-30": "+90-555-010-20-30", "TEL://112": "112", "tel:(0212)%20555.0102": "(0212) 555.0102",
                               "tel:+905550102030;ext=12": "+905550102030", "tel:*%2306%23": "*#06#", "tel:*#06#": "*#06#"] {
            #expect(CallNumber.inLink(try #require(URL(string: link))) == number, "\(link)")
        }
        #expect(CallNumber.dialable("*#06#") == nil)
        for bad in ["tel:", "tel:;ext=1", "tel:1-800-CALL", "tel:112%0A113", "tel:%D9%A1%D9%A1%D9%A2", "tel:" + String(repeating: "1", count: 33), "andromac:112"] {
            #expect(CallNumber.inLink(try #require(URL(string: bad))) == nil, "\(bad)")
        }
    }
}
