// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Testing
@testable import AndroMacKit

@Suite struct ScrubTests {
    @Test func followsThePointerAndStopsAtTheEnds() {
        #expect(Scrub(x: 75, width: 300) == Scrub(x: 25, width: 100))
        #expect(Scrub(x: 75, width: 300).fraction == 0.25)
        #expect(Scrub(x: 75, width: 300).stretch == 0)
        #expect(Scrub(x: -20, width: 300).fraction == 0)
        #expect(Scrub(x: 320, width: 300).fraction == 1)
        #expect(Scrub(x: 10, width: 0).fraction == 0)
    }

    @Test func givesLessTheFurtherItIsPulled() {
        let near = Scrub(x: 320, width: 300).stretch, far = Scrub(x: 340, width: 300).stretch
        #expect(near > 0 && far > near && far < near * 2)
        #expect(Scrub(x: 9000, width: 300).stretch <= Scrub.give)
        #expect(Scrub(x: -20, width: 300).stretch == -near)
    }
}
