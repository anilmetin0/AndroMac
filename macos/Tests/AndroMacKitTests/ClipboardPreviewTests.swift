import Testing
@testable import AndroMacKit

struct ClipboardPreviewTests {
    @Test func preservesWordsAndNormalizesWhitespaceAndRules() {
        #expect(ClipboardPreview.oneLine(" \t \r\n") == "")
        #expect(ClipboardPreview.oneLine(" İki  sözcük\n\n👩🏽‍💻\u{a0}a\u{301}\tson ") == "İki sözcük 👩🏽‍💻 a\u{301} son")
        #expect(ClipboardPreview.oneLine("a----b ===== ***** ______  --- ** _") == "a---b === *** ___ --- ** _")
        #expect(ClipboardPreview.oneLine("https://example.org/p?q=a=b") == "https://example.org/p?q=a=b")
    }
}
