// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

package enum ClipboardPreview {
    // Skip ordinary single spaces, which already have the desired representation.
    private static let spaces = try! NSRegularExpression(pattern: #"\s{2,}|[^\S ]"#)
    private static let rules = try! NSRegularExpression(pattern: #"([-=_*])\1{3,}"#)

    package static func oneLine(_ text: String) -> String {
        var source = text
        // Keep the original storage for already compact text, including cached previews.
        if source.withUTF8(isCompact) { return text }
        if let preview = source.withUTF8(compact) { return preview }
        let line = spaces.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
        return rules.stringByReplacingMatches(in: line, range: NSRange(line.startIndex..., in: line), withTemplate: "$1$1$1")
            .trimmingCharacters(in: .whitespaces)
    }

    private static func isCompact(_ bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        guard bytes.last != 32 else { return false }
        var previous: UInt8 = 32
        for byte in bytes {
            switch byte {
            case 9...13, 0xC2, 0xE1...0xE3: return false
            case 32 where previous == 32: return false
            case UInt8(ascii: "-"), UInt8(ascii: "="), UInt8(ascii: "_"), UInt8(ascii: "*"):
                if previous == byte { return false }
            default: break
            }
            previous = byte
        }
        return true
    }

    private static func compact(_ bytes: UnsafeBufferPointer<UInt8>) -> String? {
        var result = [UInt8]()
        result.reserveCapacity(bytes.count)
        var pendingSpace = false
        var run = 0
        for i in bytes.indices {
            let byte = bytes[i]
            switch byte {
            case 9...13, 32:
                pendingSpace = !result.isEmpty
                continue
            case 0xC2, 0xE1...0xE3:
                // These prefixes can introduce Unicode whitespace. A joiner in an emoji
                // shares the E2 prefix but must pass through unchanged.
                guard bytes[i...].starts(with: "\u{200D}".utf8) else { return nil }
            case UInt8(ascii: "-"), UInt8(ascii: "="), UInt8(ascii: "_"), UInt8(ascii: "*"):
                run = !pendingSpace && result.last == byte ? run + 1 : 1
                if run > 3 { continue }
            default: break
            }
            if pendingSpace {
                result.append(32)
                pendingSpace = false
            }
            result.append(byte)
        }
        return String(decoding: result, as: UTF8.self)
    }
}
