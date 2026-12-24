// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Testing
@testable import AndroMacKit

@Suite struct FocusSyncTests {
    @Test func phoneLeads() {
        var s = FocusSync()
        #expect(s.phone("a", false) == [])
        #expect(s.phone("a", true) == [.mac(true)])
        #expect(s.mac(true, connected: ["a"]) == [])        // the Mac's own report of having followed
        #expect(s.phone("a", true) == [])                   // a volume change repeats the state
        #expect(s.phone("a", false) == [.mac(false)])
        #expect(s.mac(false, connected: ["a"]) == [])
    }

    @Test func phoneLeadsAMacThatCannotBeRead() {
        var s = FocusSync()
        #expect(s.phone("a", true) == [.mac(true)])
        #expect(s.phone("a", true) == [])
        #expect(s.phone("a", false) == [.mac(false)])
    }

    @Test func macLeads() {
        var s = FocusSync()
        _ = s.phone("a", false)
        #expect(s.mac(true, connected: ["a"]) == [.phone("a", true)])
        #expect(s.phone("a", true) == [])
        #expect(s.mac(false, connected: ["a"]) == [.phone("a", false)])
        #expect(s.phone("a", false) == [])
    }

    @Test func whatTheOwnerSetStays() {
        var s = FocusSync()
        // On at both by hand: ending one leaves the other.
        _ = s.phone("a", false)
        _ = s.mac(true, connected: [])
        _ = s.phone("b", true)
        #expect(s.mac(false, connected: ["a", "b"]) == [])
        // Turned off on the phone during the Mac's: not turned on again.
        var t = FocusSync()
        _ = t.phone("a", false); _ = t.mac(true, connected: ["a"]); _ = t.phone("a", true)
        #expect(t.phone("a", false) == [])
        #expect(t.phone("a", false) == [])
        #expect(t.mac(false, connected: ["a"]) == [])
    }

    @Test func aPhoneThatWasAwayCatchesUp() {
        var s = FocusSync()
        _ = s.phone("a", false)
        #expect(s.mac(true, connected: []) == [])
        #expect(s.phone("a", false) == [.phone("a", true)])
        _ = s.phone("a", true)
        #expect(s.mac(false, connected: []) == [])
        #expect(s.phone("a", true) == [.phone("a", false)])
        #expect(s.phone("a", false) == [])
    }

    @Test func aReportOnItsWayChangesNothing() {
        var s = FocusSync()
        _ = s.phone("a", false); _ = s.mac(true, connected: ["a"])
        #expect(s.phone("a", false) == [])
        #expect(s.phone("a", true) == [])
        #expect(s.mac(false, connected: ["a"]) == [.phone("a", false)])
    }

    @Test func aPhoneThatEndedItWhileAwayFollowsAgain() {
        var s = FocusSync()
        _ = s.phone("a", false); _ = s.mac(true, connected: ["a"]); _ = s.phone("a", true)
        #expect(s.left("a") == true)
        #expect(s.phone("a", false) == [.phone("a", true)])
        // One the owner turned on is left as it was: coming back is no news.
        var t = FocusSync()
        _ = t.phone("a", true); _ = t.mac(true, connected: ["a"]); _ = t.mac(false, connected: ["a"])
        #expect(t.left("a") == false)
        #expect(t.phone("a", true) == [])
    }

    @Test func endingItTurnsBothBack() {
        var s = FocusSync()
        _ = s.phone("a", false); _ = s.mac(true, connected: ["a"]); _ = s.phone("a", true)
        #expect(s.stop(connected: ["a"]) == [.phone("a", false)])
        #expect(s.stop(connected: ["a"]) == [])
        #expect(s.phone("b", true) == [.mac(true)])
        #expect(s.stop(connected: ["b"]) == [.mac(false)])
    }

    @Test func onePhoneTakesTheOthersAlong() {
        var s = FocusSync()
        _ = s.phone("a", false); _ = s.phone("b", false)
        #expect(s.phone("a", true) == [.mac(true)])
        #expect(s.mac(true, connected: ["a", "b"]) == [.phone("b", true)])
        _ = s.phone("b", true)
        #expect(s.phone("a", false) == [.mac(false)])
        #expect(s.mac(false, connected: ["a", "b"]) == [.phone("b", false)])
    }

    /// Whatever happens in whatever order, once both sides have carried out what they were asked the
    /// exchange ends: no two devices keep switching each other.
    @Test func itSettles() {
        for seed in 0..<4096 {
            var s = FocusSync(), phone = false, mac = false, bits = seed
            for _ in 0..<6 {
                let onPhone = bits & 1 == 1; bits >>= 1
                let reads = bits & 1 == 1; bits >>= 1
                var todo: [FocusSync.Action]
                if onPhone { phone.toggle(); todo = s.phone("a", phone) } else { mac.toggle(); todo = s.mac(mac, connected: ["a"]) }
                var rounds = 0
                while let next = todo.popLast() {
                    rounds += 1
                    guard rounds < 8 else { Issue.record("\(seed) never settles"); return }
                    switch next {
                    case .mac(let on): mac = on; if reads { todo += s.mac(on, connected: ["a"]) }
                    case .phone(_, let on): phone = on; todo += s.phone("a", on)
                    }
                }
            }
        }
    }
}
