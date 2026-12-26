// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// What a stack of notifications gives to the model that sums it up, and what of its answer is shown.
public enum SummaryInput {
    /// Two are read as fast as their summary.
    public static let least = 3
    private static let most = 12, longest = 280

    /// The newest notifications, oldest of them first; nil when there is too little to sum up, or when one
    /// carries a sign-in code, which must be read as it came.
    public static func text(newestFirst: [(title: String, text: String)]) -> String? {
        let used = newestFirst.prefix(most)
        guard !used.contains(where: { VerificationCode.find(title: $0.title, text: $0.text) != nil }) else { return nil }
        let lines = used.map { entry in
            [entry.title, entry.text].filter { !$0.isEmpty }.joined(separator: ": ")
                .split(whereSeparator: \.isNewline).joined(separator: " ").prefix(longest)
        }.filter { !$0.isEmpty }
        return lines.count < least ? nil : lines.reversed().joined(separator: "\n")
    }

    /// One plain sentence, or nothing.
    public static func sentence(_ answer: String) -> String? {
        var line = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.hasSuffix("."), !line.hasSuffix("..") { line.removeLast() }
        return line.isEmpty || line.count > 200 || line.contains(where: \.isNewline) ? nil : line
    }
}
