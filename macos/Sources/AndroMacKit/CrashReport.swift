// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// The few lines of a macOS crash report (.ips) that say where the app went down. The file itself also names
/// the Mac's hardware, its identifiers and its paths.
public enum CrashReport {
    /// Nil for a file that is not a crash of `bundleID`.
    public static func summary(_ file: String, of bundleID: String) -> String? {
        guard let end = file.firstIndex(of: "\n"), let head = json(file[..<end]), head["bundleID"] as? String == bundleID else { return nil }
        let rest = file[file.index(after: end)...]
        // Some reports have the system's profile after the JSON.
        guard let body = json(rest[..<(rest.range(of: "\n\nSystem Profile:")?.lowerBound ?? rest.endIndex)]) else { return nil }
        func field(_ dictionary: Any?, _ key: String) -> String { ((dictionary as? [String: Any])?[key]).map { "\($0)" } ?? "" }
        let exception = body["exception"], images = body["usedImages"] as? [[String: Any]] ?? []
        var lines = ["\(field(head, "timestamp"))  AndroMac \(field(head, "app_version")) (\(field(head, "build_version"))), \(field(head, "os_version"))",
                     "  \(field(exception, "type")) \(field(exception, "signal")) \(field(body["termination"], "indicator"))"]
        for notes in (body["asi"] as? [String: [String]] ?? [:]).values { lines += notes.map { "  \($0)" } }
        let threads = body["threads"] as? [[String: Any]] ?? [], at = body["faultingThread"] as? Int ?? 0
        let frames = threads.indices.contains(at) ? threads[at]["frames"] as? [[String: Any]] ?? [] : []
        lines += frames.prefix(16).map { frame in
            let image = (frame["imageIndex"] as? Int).flatMap { images.indices.contains($0) ? images[$0]["name"] as? String : nil } ?? "?"
            return "  \(image) \(frame["symbol"].map { "\($0) + \(field(frame, "symbolLocation"))" } ?? "+ \(field(frame, "imageOffset"))")"
        }
        return lines.joined(separator: "\n")
    }

    private static func json(_ text: Substring) -> [String: Any]? {
        try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
    }
}
