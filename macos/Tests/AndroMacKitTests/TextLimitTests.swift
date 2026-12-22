// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct TextLimitTests {
    @Test func matchesCharacterPrefixAcrossWireBoundaries() throws {
        for limit in [0, 1, SMS.maxSnippet, SMS.maxBody, 65_536] {
            let base = String(repeating: "a", count: max(0, limit - 1))
            let inputs = [base, base + "b", base + "bc", base + "👩🏽‍💻!", base + "e\u{301}!", base + "\r\n!"]
            let data = try JSONSerialization.data(withJSONObject: inputs)
            let decoded = try #require(JSONSerialization.jsonObject(with: data) as? [String])
            for text in inputs + decoded {
                #expect(text.limited(to: limit).utf8.elementsEqual(text.prefix(limit).utf8))
            }
        }
    }
}
