// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Testing
@testable import AndroMacKit

struct NotificationTextTests {
    @Test func foldsBlankLinesWithoutSplittingCRLFOrEmoji() {
        #expect(NotificationText.tidy("  İleti\n \t\n\n👩‍💻  ") == "İleti\n\n👩‍💻")
        #expect(NotificationText.tidy("a\r\n\r\n\r\nb") == "a\r\n\r\n\r\nb")
        #expect(NotificationText.tidy("X\n \u{200d}") == "X\n")
        #expect(NotificationText.tidy("Regards\n\n____________\n\nPrivacy") == "Regards\n\nPrivacy")
        #expect(NotificationText.tidy("a\n--\nb") == "a\n--\nb")
        #expect(NotificationText.oneLine("Your app\n\nWe have\nit") == "Your app We have it")
    }

    @Test func dropsTheInvisiblePaddingOfAMail() {
        let padding = String(repeating: "\u{34F} \u{200C} \u{AD}", count: 60)
        #expect(NotificationText.tidy("Offer\n\(padding)\n\(padding)\nlog in") == "Offer\n\nlog in")
        #expect(NotificationText.tidy("Offer \(padding)log in") == "Offer log in")
        // What only looks invisible: joiners in emoji and Persian, a soft hyphen, wide spaces.
        for text in ["❤️ 👩‍💻 ok", "می‌خواهم", "Donau\u{AD}dampf", "a    b"] {
            #expect(NotificationText.tidy(text) == text)
        }
    }

    @Test func foldsAfter280CharactersOrFourBreaks() {
        let text = String(repeating: "👩‍💻", count: 280)
        #expect(!NotificationText.isLong(text, foldedLines: 4))
        #expect(NotificationText.isLong(text + "a", foldedLines: 4))
        #expect(!NotificationText.isLong("a\r\nb\nc\nd", foldedLines: 4))
        #expect(NotificationText.isLong("a\r\nb\nc\nd\u{2028}e", foldedLines: 4))
    }
}
