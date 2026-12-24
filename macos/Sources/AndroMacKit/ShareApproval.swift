// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// One Yes to a file covers the rest of the same share, which comes right behind it: from that phone, within
/// 10 s of the last file that arrived whole, and no more than one share holds (50, PROTOCOL §5).
package struct ShareApproval: Sendable {
    package let peer: String
    private var until: Date?
    private var left = 49

    package init(peer: String) { self.peer = peer }

    package mutating func covers(fileFrom peer: String, at now: Date = Date()) -> Bool {
        guard peer == self.peer, left > 0, let until, now < until else { return false }
        left -= 1
        self.until = nil
        return true
    }

    package mutating func arrived(at now: Date = Date()) { until = now + 10 }
}
