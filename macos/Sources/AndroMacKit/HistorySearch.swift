import Foundation

package struct HistorySearch {
    private let query: String
    private let literal: Bool

    package init(_ query: String) {
        self.query = query
        literal = !query.isEmpty && query.utf8.allSatisfy { $0 < 0xC6 && $0 != 0x0D && $0 != 0x0A }
    }

    // In valid UTF-8, bytes below C6 restrict scalars to U+0000...U+017F.
    // These are distinct whole characters except CRLF, excluded from literal queries.
    package struct Text {
        fileprivate let value: String
        fileprivate let literal: Bool

        package init(_ value: String) {
            self.value = value
            // Native ASCII strings expose equal lengths without a full byte scan.
            if value.utf8.prefix(32).allSatisfy({ $0 < 128 }), value.utf8.count == value.utf16.count {
                literal = true
                return
            }
            var source = value
            literal = source.withUTF8 { $0.allSatisfy { $0 < 0xC6 } }
        }
    }

    package func matches(_ text: Text) -> Bool {
        if literal && text.literal {
            guard text.value.utf8.count >= query.utf8.count else { return false }
            var source = text.value, needle = query
            return source.withUTF8 { bytes in
                needle.withUTF8 { key in
                    memmem(bytes.baseAddress, bytes.count, key.baseAddress, key.count) != nil
                }
            }
        }
        return text.value.contains(query)
    }

    package func matches(_ text: String) -> Bool {
        literal ? matches(Text(text)) : text.contains(query)
    }
}
