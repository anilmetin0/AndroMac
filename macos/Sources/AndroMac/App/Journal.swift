// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Foundation

/// What AndroMac did and what went wrong, for a problem report. Kept on this Mac only, without
/// names, addresses or content, also after a restart.
enum Journal {
    private static let file = LogFile(folder: .libraryDirectory.appending(path: "Logs/AndroMac"))

    static func note(_ line: String) {
        NSLog("%@", "AndroMac: " + line)
        if !DemoMode.isOn { file.add(ProblemReport.redacted(line, names: [])) }
    }

    /// With its domain and code: the words come in the user's language.
    static func why(_ error: any Error) -> String {
        let plain = error as NSError
        return "\(plain.localizedDescription) [\(plain.domain) \(plain.code)]"
    }

    static var text: String { file.text() }
    static func clear() { file.clear() }
}
