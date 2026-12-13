import Foundation

package enum ClipboardPreview {
    // Skip ordinary single spaces, which already have the desired representation.
    private static let spaces = try! NSRegularExpression(pattern: #"\s{2,}|[^\S ]"#)
    private static let rules = try! NSRegularExpression(pattern: #"([-=_*])\1{3,}"#)

    package static func oneLine(_ text: String) -> String {
        var source = text
        if let preview = source.withUTF8(compact) { return preview }
        let line = spaces.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
        return rules.stringByReplacingMatches(in: line, range: NSRange(line.startIndex..., in: line), withTemplate: "$1$1$1")
            .trimmingCharacters(in: .whitespaces)
    }

    private static func compact(_ bytes: UnsafeBufferPointer<UInt8>) -> String? {
        var result = [UInt8]()
        result.reserveCapacity(bytes.count)
        var pendingSpace = false
        var run = 0
        for byte in bytes {
            // Non-ASCII whitespace starts with C2 (NEL, NBSP) or E1…E3 (U+1680…U+3000).
            // Let ICU handle those ranges, including Foundation’s edge trimming.
            if byte == 0xC2 || (0xE1...0xE3).contains(byte) { return nil }
            if byte == 32 || (9...13).contains(byte) {
                pendingSpace = !result.isEmpty
                continue
            }
            if pendingSpace {
                result.append(32)
                pendingSpace = false
            }
            switch byte {
            case UInt8(ascii: "-"), UInt8(ascii: "="), UInt8(ascii: "_"), UInt8(ascii: "*"):
                run = result.last == byte ? run + 1 : 1
                if run > 3 { continue }
            default: break
            }
            result.append(byte)
        }
        return String(decoding: result, as: UTF8.self)
    }
}
