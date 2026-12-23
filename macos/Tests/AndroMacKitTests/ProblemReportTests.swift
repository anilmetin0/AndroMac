// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

/// The same cases as `ProblemReportTest.kt`.
struct ProblemReportTests {
    @Test(arguments: [
        ("failed to connect to /192.168.1.23 (port 48653)", "failed to connect to /<ip> (port 48653)"),
        ("from fe80::1c2d:3e4f%en0 and 2a02:e0:1:2:3:4:5:6", "from <ip> and <ip>"),
        ("The file “Kira sözleşmesi.pdf” couldn’t be saved", "The file “…” couldn’t be saved"),
        ("open failed: /storage/emulated/0/Download/my cv.pdf: EACCES", "open failed: <path>: EACCES"),
        ("ada@example.com sent https://example.com/a?b=c", "<email> sent <link>"),
        ("Ada's Mac mini and Ada, not Adana", "<name> and <name>, not Adana"),
        ("peer 3f:2a:11:9c:00:fe +90 532 000 00 00", "peer <mac address> <number>"),
        ("key 9f86d081884c7d659a2feaa0c55ad015", "key <key>"),
        // What a report is for stays.
        ("2026-12-23T18:07:42Z AndroMac: Keychain read error (-25308)", "2026-12-23T18:07:42Z AndroMac: Keychain read error (-25308)"),
        ("at dev.andromac.net.LinkService$connect$2.invokeSuspend(LinkService.kt:408)", "at dev.andromac.net.LinkService$connect$2.invokeSuspend(LinkService.kt:408)"),
        ("AndroMac 2.0.0 (361)", "AndroMac 2.0.0 (361)"),
    ])
    func redacts(_ line: String, _ expected: String) {
        #expect(ProblemReport.redacted(line, names: ["Ada", "Ada's Mac mini", "", "M"]) == expected)
    }

    @Test func fillsTheForm() {
        #expect(ProblemReport.formURL([("macos", "macOS 27.3, Mac15,3")]).absoluteString
            == "https://github.com/anilmetin0/AndroMac/issues/new?template=bug_report.yml&macos=macOS%2027.3,%20Mac15,3")
    }
}
