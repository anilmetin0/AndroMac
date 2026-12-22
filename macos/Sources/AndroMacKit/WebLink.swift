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
        guard !text.isEmpty, let detector else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        let ns = text as NSString
        var result: URL?
        detector.enumerateMatches(in: text, range: range) { match, _, stop in
            // A link cut short by an ellipsis is not the address the sender intended.
            guard let match, let url = match.url, isWeb(url),
                  !isCutOff(ns, after: NSMaxRange(match.range)) else { return }
            result = url
            stop.pointee = true
        }
        return result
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
