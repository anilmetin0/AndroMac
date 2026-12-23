// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// Where a call's sound belongs when the phone opens the Bluetooth audio channel.
///
/// Android sends every call to a connected hands-free device, also one the user just answered with
/// the phone at their ear. That first try goes back to the phone. When the channel opens again, or
/// later in the call, the user chose Bluetooth on the phone, and the sound stays on the Mac.
public struct CallAudio: Equatable, Sendable {
    /// Answered, dialed or taken over on this Mac.
    public private(set) var wanted = false
    private var returned = false
    private var sentToPhone: Date?

    public init() {}

    public mutating func useMac() { wanted = true; sentToPhone = nil }
    public mutating func usePhone(at now: Date = Date()) { wanted = false; returned = true; sentToPhone = now }
    public mutating func callEnded() { self = CallAudio() }

    /// Whether the channel that just opened may stay. `since` is when the call was picked up or
    /// dialed; nil while it only rings.
    public mutating func opened(since: Date?, at now: Date = Date()) -> Bool {
        guard let since else { return false }
        if wanted { return true }
        // The answer to "use the phone" can cross a channel that was already opening.
        if let sentToPhone, now.timeIntervalSince(sentToPhone) < 2 { return false }
        if !returned, now.timeIntervalSince(since) < 5 {
            returned = true
            return false
        }
        wanted = true
        return true
    }
}

public enum CallNumber {
    /// What may be dialed: an optional + and digits. Codes with * and # are left out, because some of
    /// them change the line itself, such as call forwarding.
    public static func dialable(_ typed: String) -> String? {
        let bare = typed.filter { !" -().\u{00A0}\u{202A}\u{202C}".contains($0) }
        let digits = bare.hasPrefix("+") ? bare.dropFirst() : bare[...]
        guard (2...20).contains(digits.count), digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return bare
    }
}
