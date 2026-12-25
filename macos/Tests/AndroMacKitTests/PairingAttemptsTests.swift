// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

@Suite struct PairingAttemptsTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test(arguments: [WireError.Showing.code, .nothing, .paired])
    func fiveInTenMinutesHoweverManyAreTried(showing: WireError.Showing) {
        var attempts = PairingAttempts()
        let believed = (0..<1000).filter { attempts.believes(showing, at: start.addingTimeInterval(Double($0) * 0.5)) == showing }
        #expect(believed == [0, 1, 2, 3, 4])
        #expect(attempts.believes(showing, at: start.addingTimeInterval(601)) == showing)
    }

    @Test func threeTurnedAwayAndNobodyNewAsksForTenMinutes() {
        var attempts = PairingAttempts()
        for _ in 0..<2 { attempts.rejected(at: start) }
        let afterTwo = attempts.mayAsk(at: start)
        attempts.rejected(at: start)
        let afterThree = [599.0, 601].map { attempts.mayAsk(at: start.addingTimeInterval($0)) }
        for _ in 0..<3 { attempts.rejected(at: start) }
        attempts.approved()
        let approved = attempts.mayAsk(at: start)
        #expect(afterTwo && afterThree == [false, true] && approved)
    }

    @Test func aForgottenPhoneLeavesANewOneItsAttempts() {
        var attempts = PairingAttempts()
        for _ in 0..<20 { _ = attempts.believes(.paired, at: start) }
        #expect(attempts.believes(.paired, at: start) == .unknown)
        #expect(attempts.believes(.code, at: start) == .code)
    }
}
