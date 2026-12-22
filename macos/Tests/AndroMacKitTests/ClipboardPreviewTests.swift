// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Testing
@testable import AndroMacKit

struct ClipboardPreviewTests {
    @Test func compactLineAndLateEdits() {
        let line = String(repeating: "abc def ", count: 8191) + "z"
        #expect(ClipboardPreview.oneLine(line) == line)
        #expect(ClipboardPreview.oneLine(line + "  end ") == line + " end")
        #expect(ClipboardPreview.oneLine(line + "____") == line + "___")
    }

    @Test func joinedEmojiAndWhitespaceSeparateRuleRuns() {
        let text = "----   -----👩‍💻====\t====\u{200D}"
        #expect(ClipboardPreview.oneLine(text).utf8.elementsEqual("--- ---👩‍💻=== ===\u{200D}".utf8))
        #expect(ClipboardPreview.oneLine("👩‍💻\u{2002}\u{2003}🏳️‍🌈") == "👩‍💻 🏳️‍🌈")
    }

    @Test func keepsRunsSeparateAndPreservesMultibyteText() {
        let text = "\t----====___***   *****\r\n---A-----\u{0}💡  ş  \u{b}\u{c}"
        #expect(ClipboardPreview.oneLine(text) == "---===___*** *** ---A---\u{0}💡 ş")
        #expect(ClipboardPreview.oneLine("") == "")
    }

    @Test func preservesUnicodeSpaceAndJoinerRules() {
        for separator in ["\u{85}", "\u{a0}", "\u{1680}", "\u{2007}", "\u{2028}", "\u{202f}", "\u{205f}", "\u{3000}"] {
            #expect(ClipboardPreview.oneLine("A\(separator)\t B") == "A B")
        }
        #expect(ClipboardPreview.oneLine("\u{200b}👩‍💻  ====\u{200b}") == "👩‍💻 ===")
    }

    @Test func preservesWordsAndNormalizesWhitespaceAndRules() {
        #expect(ClipboardPreview.oneLine(" \t \r\n") == "")
        #expect(ClipboardPreview.oneLine(" İki  sözcük\n\n👩🏽‍💻\u{a0}a\u{301}\tson ") == "İki sözcük 👩🏽‍💻 a\u{301} son")
        #expect(ClipboardPreview.oneLine("a----b ===== ***** ______  --- ** _") == "a---b === *** ___ --- ** _")
        #expect(ClipboardPreview.oneLine("https://example.org/p?q=a=b") == "https://example.org/p?q=a=b")
    }
}
