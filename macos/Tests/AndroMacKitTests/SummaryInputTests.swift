// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Testing

@Suite struct SummaryInputTests {
    @Test func oldestFirstOnOneLineEach() {
        #expect(SummaryInput.text(newestFirst: [("Ece", "I bring dessert"), ("Deniz", "Ten minutes\nlate"), ("", "Dinner at 8?")])
            == "Dinner at 8?\nDeniz: Ten minutes late\nEce: I bring dessert")
    }

    @Test func tooFewOrEmptyIsNothing() {
        #expect(SummaryInput.text(newestFirst: [("Ece", "Hi"), ("Deniz", "Hello")]) == nil)
        #expect(SummaryInput.text(newestFirst: [("Ece", "Hi"), ("Deniz", "Hello"), ("", "")]) == nil)
    }

    @Test func aSignInCodeIsNeverSummedUp() {
        #expect(SummaryInput.text(newestFirst: [("Bank", "Your verification code is 482913"), ("Ece", "Hi"), ("Deniz", "Hello")]) == nil)
    }

    @Test func longOnesAreCut() throws {
        let long = String(repeating: "a", count: 5000)
        let text = try #require(SummaryInput.text(newestFirst: Array(repeating: ("", long), count: 40)))
        #expect(text.count < 3500)
    }

    @Test func onlyOneSentenceIsShown() {
        #expect(SummaryInput.sentence(" Dinner is at 8. ") == "Dinner is at 8")
        #expect(SummaryInput.sentence("one\ntwo") == nil)
        #expect(SummaryInput.sentence("") == nil)
        #expect(SummaryInput.sentence(String(repeating: "a", count: 300)) == nil)
    }
}
