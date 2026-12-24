// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

@Suite struct ShareApprovalTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func onlyRightBehindAFileThatArrived() {
        var share = ShareApproval(peer: "a")
        let early = share.covers(fileFrom: "a", at: now)
        share.arrived(at: now)
        let other = share.covers(fileFrom: "b", at: now)
        let next = share.covers(fileFrom: "a", at: now + 9)
        let again = share.covers(fileFrom: "a", at: now + 9)       // the one before has not arrived
        share.arrived(at: now + 20)
        let late = share.covers(fileFrom: "a", at: now + 30)
        #expect([early, other, next, again, late] == [false, false, true, false, false])
    }

    @Test func noMoreThanOneShareHolds() {
        var share = ShareApproval(peer: "a")
        let covered = (0..<200).filter { _ in
            share.arrived(at: now)
            return share.covers(fileFrom: "a", at: now)
        }
        #expect(covered.count == 49)
    }
}
