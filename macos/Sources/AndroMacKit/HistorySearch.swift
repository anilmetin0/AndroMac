// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

package struct HistorySearch {
    private let query: String
    private let literal: Bool

    package init(_ query: String) {
        self.query = query
        literal = !query.isEmpty && query.utf8.allSatisfy { $0 < 0xC6 && $0 != 0x0D && $0 != 0x0A }
    }

    /// A typed search or a name as it is compared: lowercase, and the Turkish İ, I and ı one letter, whatever
    /// the Mac's language.
    package static func key(_ text: String) -> String { fold(text.lowercased()) }

    fileprivate static func fold(_ lower: String) -> String {
        guard lower.utf8.contains(where: { $0 == 0xCC || $0 == 0xC4 }) else { return lower }
        return lower.replacingOccurrences(of: "i\u{307}", with: "i").replacingOccurrences(of: "ı", with: "i")
    }

    // In valid UTF-8, bytes below C6 restrict scalars to U+0000...U+017F.
    // These are distinct whole characters except CRLF, excluded from literal queries.
    package struct Text {
        fileprivate let value: String
        fileprivate let literal: Bool
        fileprivate let normalization: Normalization?

        // Main-actor history filters reuse this check only after the first byte miss.
        fileprivate final class Normalization {
            private let value: String
            init(_ value: String) { self.value = value }
            lazy var isNFC = value.precomposedStringWithCanonicalMapping.utf8.elementsEqual(value.utf8)
        }

        package init(lowercasing text: String) {
            // Foundation handles long Latin strings faster but can truncate at NUL
            // and differs from Swift for contextual mappings such as final sigma.
            var source = text
            if text.utf8.count >= 128, !Self.isASCII(text),
               source.withUTF8({ $0.allSatisfy { $0 > 0 && $0 < 0xC6 } }) {
                self.init(HistorySearch.fold(text.lowercased(with: nil)))
            } else {
                self.init(HistorySearch.key(text))
            }
        }

        private static func isASCII(_ value: String) -> Bool {
            value.utf8.prefix(32).allSatisfy { $0 < 128 } && value.utf8.count == value.utf16.count
        }

        package init(_ value: String) {
            self.value = value
            var source = value
            literal = Self.isASCII(value) || source.withUTF8 { $0.allSatisfy { $0 < 0xC6 } }
            normalization = !literal && value.utf8.count >= 256 ? Normalization(value) : nil
        }
    }

    package func matches(_ text: Text) -> Bool {
        if literal && (text.literal || text.normalization != nil) {
            var source = text.value, needle = query
            let found = source.utf8.count >= needle.utf8.count && source.withUTF8 { bytes in
                needle.withUTF8 { key in
                    memmem(bytes.baseAddress, bytes.count, key.baseAddress, key.count) != nil
                }
            }
            // A Latin query is already NFC. A byte miss rules it out in NFC text,
            // but a hit can be part of a larger character, such as i plus a dot.
            if text.literal { return found }
            if !found && text.normalization?.isNFC == true { return false }
        }
        return text.value.contains(query)
    }

    package func matches(_ text: String) -> Bool {
        literal ? matches(Text(text)) : text.contains(query)
    }
}
