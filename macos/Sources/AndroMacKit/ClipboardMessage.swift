// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

package struct ClipboardMessage: Encodable, Sendable {
    private let t = "clipboard"
    package let text: String
    private let ts: Int
    /// A password manager's copy, which the phone keeps out of its history too. Left out when it is not.
    package let sensitive: Bool?

    package init(_ raw: String, sensitive: Bool = false, timestamp: Int = Int(Date().timeIntervalSince1970 * 1000)) {
        text = Self.clipped(raw)
        ts = timestamp
        self.sensitive = sensitive ? true : nil
    }

    package static func clipped(_ raw: String) -> String {
        let limit = 64 * 1024
        let size = raw.utf8.count
        if size <= limit { return raw }

        // Each non-continuation byte starts one scalar. If those fit, all Characters fit.
        if size <= 4 * limit, raw.utf8.withContiguousStorageIfAvailable({ bytes in
            var scalars = 0
            for byte in bytes { scalars += byte & 0xC0 == 0x80 ? 0 : 1 }
            if scalars <= limit { return true }
            // CRLF is one Character. Count pairs only when they could bring ASCII under the limit.
            guard scalars == size, size <= 2 * limit, bytes.contains(13) else { return false }
            var pairs = 0
            for i in 1..<size where bytes[i] == 10 && bytes[i - 1] == 13 { pairs += 1 }
            return size - pairs <= limit
        }) == true { return raw }
        return String(raw.prefix(limit))
    }

    package func json() throws -> Data {
        // JSONSerialization handles densely escaped text faster than JSONEncoder.
        // Only the encoder below writes the mark of a password.
        if sensitive == nil, text.utf8.count >= 1024, text.utf8.withContiguousStorageIfAvailable({ bytes in
            var escapes = 0
            for byte in bytes where byte < 32 || byte == 34 || byte == 92 {
                escapes += 1
                if escapes > bytes.count / 32 { return true }
            }
            return false
        }) == true {
            return try JSONSerialization.data(withJSONObject: ["t": t, "text": text, "ts": ts],
                                              options: .withoutEscapingSlashes)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return try encoder.encode(self)
    }
}
