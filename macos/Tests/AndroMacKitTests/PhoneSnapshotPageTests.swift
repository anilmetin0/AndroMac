// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Foundation
import Testing

@Test func aLinkOnlyOpensAPageWeKnow() {
    for page in PhoneSnapshot.Page.allCases { #expect(PhoneSnapshot.Page(url: page.url) == page) }
    for link in ["andromac://ring", "andromac:", "andromac:///messages", "https://messages", "file:///messages"] {
        #expect(PhoneSnapshot.Page(url: URL(string: link)!) == nil)
    }
}
