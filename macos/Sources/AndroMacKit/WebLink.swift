// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// The first web address in a notification, for an Open link button on the Mac.
///
/// Only http and https: text from the phone never gets to open a file, a mail draft or another
/// app's URL scheme. A bare "github.com/…" counts, as a link detector reads it, and opens as http.
public enum WebLink {

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    public static func find(in text: String) -> URL? {
        var first: URL?
        each(in: text) { _, url in
            first = url
            return false
        }
        return first
    }

    /// Every address in the text, each once.
    public static func all(in text: String) -> [URL] {
        var found: [URL] = []
        each(in: text) { _, url in
            if !found.contains(url) { found.append(url) }
            return true
        }
        return found
    }

    /// The text with every address in it as a link.
    public static func linked(_ text: String) -> AttributedString {
        var out = AttributedString(text)
        each(in: text) { range, url in
            if let range = Range(range, in: out) { out[range].link = url }
            return true
        }
        return out
    }

    /// Until `body` returns false.
    private static func each(in text: String, _ body: (NSRange, URL) -> Bool) {
        guard !text.isEmpty, let detector else { return }
        let ns = text as NSString
        detector.enumerateMatches(in: text, range: NSRange(location: 0, length: ns.length)) { match, _, stop in
            // A link cut short by an ellipsis is not the address the sender intended.
            guard let match, let url = match.url, isWeb(url),
                  !isCutOff(ns, after: NSMaxRange(match.range)) else { return }
            if !body(match.range, url) { stop.pointee = true }
        }
    }

    private static func isCutOff(_ text: NSString, after end: Int) -> Bool {
        let rest = text.substring(from: end)
        return rest.hasPrefix("…") || rest.hasPrefix("...")
    }

    /// An http or https URL with a host: the only kind the Mac opens on the phone's word.
    public static func isWeb(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        return url.host?.isEmpty == false
    }
}
