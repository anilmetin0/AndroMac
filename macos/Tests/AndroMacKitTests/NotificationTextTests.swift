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
    }

    @Test func foldsAfter280CharactersOrFourBreaks() {
        let text = String(repeating: "👩‍💻", count: 280)
        #expect(!NotificationText.isLong(text, foldedLines: 4))
        #expect(NotificationText.isLong(text + "a", foldedLines: 4))
        #expect(!NotificationText.isLong("a\r\nb\nc\nd", foldedLines: 4))
        #expect(NotificationText.isLong("a\r\nb\nc\nd\u{2028}e", foldedLines: 4))
    }
}
