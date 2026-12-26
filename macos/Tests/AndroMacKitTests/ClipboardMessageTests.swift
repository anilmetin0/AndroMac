// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct ClipboardMessageTests {
    @Test func crlfCountsAsOneButIsolatedReturnsDoNot() {
        let pairs = String(repeating: "\r\n", count: 32_768)
        for suffix in ["\r", "\r\n", "\n\r", "\r\r", "X\n"] {
            let raw = pairs + String(repeating: "a", count: 32_767) + suffix + "!"
            #expect(ClipboardMessage.clipped(raw).utf8.elementsEqual(raw.prefix(65_536).utf8))
        }
    }

    @Test func aLongSecretKeepsItsMark() throws {
        let data = try ClipboardMessage(String(repeating: "\"\n", count: 1024), sensitive: true).json()
        let obj = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(obj["sensitive"] as? Bool == true)
    }

    @Test func preservesCharacterBoundariesAndWireFields() throws {
        let limit = 65_536
        for unit in ["a", "İ", "語", "😃", "👩🏽‍💻", "e\u{301}", "\r\n", "\"\\/\n\u{0}"] {
            for n in [12, limit / unit.utf8.count, limit - 1, limit, limit + 1] {
                let raw = String(repeating: unit, count: n) + "!"
                let expected = raw.prefix(limit)
                let message = ClipboardMessage(raw, timestamp: 1_730_000_000_000)
                #expect(message.text.utf8.elementsEqual(expected.utf8))
                let data = try message.json()
                let obj = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
                #expect(obj.count == 3)
                #expect(obj["t"] as? String == "clipboard")
                #expect(obj["ts"] as? Int == 1_730_000_000_000)
                let text = try #require(obj["text"] as? String)
                #expect(text.utf8.elementsEqual(expected.utf8))
            }
        }
    }
}
