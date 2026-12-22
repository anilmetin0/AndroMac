// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

package enum NotificationText {
    /// Without the blank lines apps pad their text with: a mail's big text ending in empty lines
    /// was drawn as a tall row with nothing in its lower half.
    package static func tidy(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.utf8.contains(10) {
            return trimmed.allSatisfy(\.isWhitespace) ? "" : trimmed
        }
        return foldBlankLines(trimmed)
    }

    private static func foldBlankLines(_ trimmed: String) -> String {
        var lines: [Substring] = []
        var hasBlank = false
        func appendLine(_ line: Substring) {
            if line.allSatisfy(\.isWhitespace) {
                hasBlank = true
                if lines.last?.isEmpty != true { lines.append("") }
            } else {
                lines.append(line)
            }
        }
        let bytes = trimmed.utf8
        var start = bytes.startIndex
        // A standalone LF is a character boundary. Preserve CRLF as a single character.
        for end in bytes.indices where bytes[end] == 10 {
            if end > start, bytes[bytes.index(before: end)] == 13 { continue }
            appendLine(trimmed[start..<end])
            start = bytes.index(after: end)
        }
        appendLine(trimmed[start...])
        return hasBlank ? lines.joined(separator: "\n") : trimmed
    }

    /// More than the folded lines hold: a rough count, by length and by line breaks.
    package static func isLong(_ text: String, foldedLines: Int) -> Bool {
        var breaks = 0
        for (index, character) in text.enumerated() {
            if index == 280 { return true }
            if character.isNewline {
                breaks += 1
                if breaks == foldedLines { return true }
            }
        }
        return false
    }
}
