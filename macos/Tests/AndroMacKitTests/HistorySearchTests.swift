// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct HistorySearchTests {
    @Test func byteMissNeverSkipsCanonicalOrPartialCharacterChecks() {
        let prefix = String(repeating: "👩‍💻", count: 32)
        for suffix in ["i\u{307}stanbul", "s\u{327}ehir", "ö", "o\u{308}", "a\u{0}b", "a\u{FE0F}", "i\u{307} i"] {
            let text = prefix + suffix
            let cached = HistorySearch.Text(text)
            for query in ["missing", "i", "istanbul", "ş", "ö", "a", "a\u{0}b", "👩", "missing"] {
                #expect(HistorySearch(query).matches(cached) == text.contains(query))
            }
        }
    }

    @Test func lowercasedHistoryPreservesNulsDottedIAndFinalSigma() {
        let prefix = String(repeating: "IĞDIR Örnek ", count: 16)
        for suffix in ["İSTANBUL", "ş\u{0}SON", "ΟΣ", "S\u{327}", "👩‍💻"] {
            let text = prefix + suffix
            let cached = HistorySearch.Text(lowercasing: text)
            for query in [text.lowercased(), "son", "istanbul", "i\u{307}stanbul", "ος", "οσ", "ş"] {
                #expect(HistorySearch(HistorySearch.key(query)).matches(cached) == HistorySearch.key(text).contains(HistorySearch.key(query)))
            }
        }
    }

    @Test func dottedAndDotlessIAreOneLetter() {
        let long = String(repeating: "Örnek satır ", count: 16) + "İSTANBUL"
        for (query, text) in [("iş", "İşCep"), ("istanbul", "İstanbulkart"), ("ışık", "IŞIK"), ("işcep", "İŞCEP"), ("IŞIK", "Işık"), ("istanbul", "I\u{307}STANBUL"), ("istanbul", long)] {
            #expect(HistorySearch(HistorySearch.key(query)).matches(HistorySearch.key(text)), "\(query) in \(text)")
            #expect(HistorySearch(HistorySearch.key(query)).matches(HistorySearch.Text(lowercasing: text)))
        }
    }

    @Test func cachedLatinTextMatchesSwiftAcrossTheFastPathBoundary() {
        let latin = (0...0x17F).map { String(UnicodeScalar($0)!) }.joined()
        #expect(Set(latin).count == 0x180)
        let samples = [latin, "Çığ şüphe örnek satır", "ş\r\nı", "s\u{327}", "İ".lowercased(),
                       String(repeating: "x", count: 64) + "o\u{308}", "ſƀ", "a👩‍💻b"]
        for sample in samples {
            let cached = HistorySearch.Text(sample)
            for query in ["ş", "s\u{327}", "s", "i", "ı", "ö", "o", "örnek", "ſ", "ƀ", "\r", "\n", "👩"] {
                #expect(HistorySearch(query).matches(cached) == sample.contains(query))
            }
        }
    }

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
