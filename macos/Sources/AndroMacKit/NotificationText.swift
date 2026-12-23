// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

package enum NotificationText {
    /// Without the blank lines apps pad their text with: a mail's big text ending in empty lines
    /// was drawn as a tall row with nothing in its lower half.
    package static func tidy(_ text: String) -> String {
        let trimmed = withoutPadding(text).trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.utf8.contains(10) {
            return trimmed.allSatisfy(\.isWhitespace) ? "" : trimmed
        }
        return foldBlankLines(trimmed)
    }

    /// Tidied and on one line: a paragraph break is one space, not one for every line feed.
    package static func oneLine(_ text: String) -> String {
        tidy(text).split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    /// A mail hides what follows its preview behind hundreds of characters that draw nothing
    /// (U+034F, U+200C, U+00AD between spaces), which left a hole in the middle of an opened card.
    /// A run of them is one space; a single one, as inside an emoji or a Persian word, stays.
    private static func withoutPadding(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: isInvisible) else { return text }
        var kept = "", run = "", length = 0, hidden = false
        func endRun() {
            kept += length > 2 && hidden ? " " : run
            (run, length, hidden) = ("", 0, false)
        }
        for character in text {
            if !character.isNewline, character.unicodeScalars.allSatisfy({ $0.properties.isWhitespace || isInvisible($0) }) {
                run.append(character)
                length += 1
                hidden = hidden || character.unicodeScalars.contains(where: isInvisible)
            } else {
                endRun()
                kept.append(character)
            }
        }
        endRun()
        return kept
    }

    private static func isInvisible(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value > 0xA0 && scalar.properties.isDefaultIgnorableCodePoint
    }

    private static func foldBlankLines(_ trimmed: String) -> String {
        var lines: [Substring] = []
        var hasBlank = false
        func appendLine(_ line: Substring) {
            if line.allSatisfy(\.isWhitespace) || isRule(line) {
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

    /// A mail's drawn separator ("________"): in a narrow card it wrapped into two crooked lines.
    private static func isRule(_ line: Substring) -> Bool {
        let marks = line.filter { !$0.isWhitespace }
        return marks.count >= 4 && marks.allSatisfy { "_-=*~–—─━".contains($0) }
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
