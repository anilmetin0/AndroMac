import Foundation

package enum ClipboardPreview {
    // Skip ordinary single spaces, which already have the desired representation.
    private static let spaces = try! NSRegularExpression(pattern: #"\s{2,}|[^\S ]"#)
    private static let rules = try! NSRegularExpression(pattern: #"([-=_*])\1{3,}"#)

    package static func oneLine(_ text: String) -> String {
        let line = spaces.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
        return rules.stringByReplacingMatches(in: line, range: NSRange(line.startIndex..., in: line), withTemplate: "$1$1$1")
            .trimmingCharacters(in: .whitespaces)
    }
}
