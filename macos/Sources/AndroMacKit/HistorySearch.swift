import Foundation

package struct HistorySearch {
    private let query: String
    private let literal: Bool

    package init(_ query: String) {
        self.query = query
        literal = query.utf8.allSatisfy { $0 < 128 && $0 != 0x0D && $0 != 0x0A }
    }

    package func matches(_ text: String) -> Bool {
        // Check a short prefix first to avoid counting UTF-16 units in long Unicode text.
        // UTF-8 and UTF-16 lengths agree only for ASCII. Excluding CR and LF from the
        // query keeps literal matches from splitting the one ASCII cluster, CRLF.
        if literal, text.utf8.prefix(32).allSatisfy({ $0 < 128 }),
           text.utf8.count == text.utf16.count {
            return (text as NSString).range(of: query, options: .literal).location != NSNotFound
        }
        return text.contains(query)
    }
}
