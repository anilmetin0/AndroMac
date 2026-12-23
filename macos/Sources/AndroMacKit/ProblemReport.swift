// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// What a problem report may hold. It ends up on a public page, so everything that says who somebody
/// is or what they have is taken out. `core/ProblemReport.kt` has the same rules.
public enum ProblemReport {

    private static let rules: [(pattern: String, with: String)] = [
        ("“[^”\\n]*”", "“…”"),   // Foundation puts file names in these
        ("(?i)\\b(?:https?|content|file)://\\S+", "<link>"),
        ("(?<![\\w.])/(?:storage|sdcard|Users|home|Volumes|data/user)/[^\\n:]*", "<path>"),
        ("[\\w.+-]+@[\\w-]+(?:\\.[\\w-]+)+", "<email>"),
        ("(?i)(?<![\\w:])(?:[0-9a-f]{2}:){5}[0-9a-f]{2}(?![\\w:])", "<mac address>"),
        ("(?i)(?<![\\w:])(?:(?:[0-9a-f]{1,4}:){7}[0-9a-f]{1,4}|(?=[0-9a-f:]*::)[0-9a-f:]{3,})(?:%\\w+)?(?![\\w:])", "<ip>"),
        ("(?<![\\w.])(?:\\d{1,3}\\.){3}\\d{1,3}(?![\\w.]*\\d)", "<ip>"),
        ("(?<!\\w)\\+\\d[\\d ()-]{7,}\\d", "<number>"),
        ("(?<![\\w+/-])(?=[A-Za-z+/_-]*\\d)[A-Za-z0-9+/_-]{24,}={0,2}", "<key>"),
    ]

    /// `names`: this user, their devices.
    public static func redacted(_ text: String, names: [String]) -> String {
        var text = text
        for rule in rules { text = text.replacingOccurrences(of: rule.pattern, with: rule.with, options: .regularExpression) }
        // After the rules, or an address with a name in it is no longer one. The longest first: "Ada's MacBook" before "Ada".
        for name in Set(names).filter({ $0.count > 2 }).sorted(by: { $0.count > $1.count }) {
            text = text.replacingOccurrences(of: "(?<![\\p{L}\\p{N}])\(NSRegularExpression.escapedPattern(for: name))(?![\\p{L}\\p{N}])",
                                             with: "<name>", options: [.regularExpression, .caseInsensitive])
        }
        return text
    }

    /// The bug form on GitHub with `fields` filled in, by the ids in `bug_report.yml`.
    public static func formURL(_ fields: [(id: String, value: String)]) -> URL {
        Release.repositoryURL.appending(path: "issues/new").appending(queryItems:
            [URLQueryItem(name: "template", value: "bug_report.yml")] + fields.map { URLQueryItem(name: $0.id, value: $0.value) })
    }
}
