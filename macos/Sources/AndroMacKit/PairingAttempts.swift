// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// How many attempts an unknown peer may drop or replace once it has seen their code. The code is six
/// digits: somebody between the two devices who could go on for free would do so until the Mac's code
/// equals the one on the phone. For all peers together, because a new key costs nothing.
package struct PairingAttempts: Sendable {
    private var strangers: [Date] = []
    /// Phones that were paired here and prove it are counted apart: one that has not heard yet that it
    /// was forgotten must not use up a new phone's attempts, nor may it go on for free.
    private var forgotten: [Date] = []
    /// When the user last turned phones away. Somebody with a new key each time is muted by none of them.
    private var turnedAway: [Date] = []

    package init() {}

    /// What to make of a peer that says it shows `showing`; past the limit its word counts for nothing.
    package mutating func believes(_ showing: WireError.Showing, at now: Date) -> WireError.Showing {
        let allowed = showing == .paired ? Self.allows(&forgotten, at: now) : Self.allows(&strangers, at: now)
        return allowed ? showing : .unknown
    }

    package mutating func rejected(at now: Date) { turnedAway.append(now) }
    package mutating func approved() { turnedAway = [] }

    /// Whether a phone never seen before may ask: not for ten minutes once three were turned away.
    package mutating func mayAsk(at now: Date) -> Bool {
        turnedAway.removeAll { now.timeIntervalSince($0) > 600 }
        return turnedAway.count < 3
    }

    private static func allows(_ times: inout [Date], at now: Date) -> Bool {
        times.removeAll { now.timeIntervalSince($0) > 600 }
        guard times.count < 5 else { return false }
        times.append(now)
        return true
    }
}
