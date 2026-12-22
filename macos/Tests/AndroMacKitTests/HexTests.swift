// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct HexTests {
    @Test func preservesLowercaseAndLeadingZeros() {
        let bytes = Data(UInt8.min...UInt8.max)
        #expect(bytes.lowercaseHex == bytes.map { String(format: "%02x", $0) }.joined())
        #expect(bytes[8..<16].lowercaseHex == "08090a0b0c0d0e0f")
        #expect(Data().lowercaseHex.isEmpty)
    }

    @Test func preservesDeviceIdentity() {
        let key = Data("abc".utf8)
        #expect(PairedDevice.id(of: key) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(PairedDevice.fingerprint(of: key) == "ba7816bf")
    }
}
