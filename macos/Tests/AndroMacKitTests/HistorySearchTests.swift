import Foundation
import Testing
@testable import AndroMacKit

struct HistorySearchTests {
    @Test func literalSearchRespectsByteLengthsAndEmbeddedZeros() {
        let text = String(repeating: "a", count: 1024) + "\u{0}end"
        for query in ["", "a\u{0}e", "a\u{0}x", "end", text, text + "x"] {
            let search = HistorySearch(query)
            #expect(search.matches(text) == text.contains(query))
            #expect(!search.matches(""))
        }
    }

    @Test func preservesCharacterBoundariesAndCanonicalMatches() {
        let samples = [String(repeating: "x", count: 64) + "a\u{301}", "abc", "a\u{0}b", "a\r\nb", "a\u{301}", "ee\u{301}", "İstanbul", "👩‍💻", "🇹🇷"]
        for query in ["a", "b", "abc", "\u{0}", "\r", "\n", "\r\n", "é", "\u{301}", "i", "👩", "🇹"] {
            let search = HistorySearch(query)
            for text in samples.map({ $0.lowercased() }) {
                #expect(search.matches(text) == text.contains(query))
            }
        }
    }
}
