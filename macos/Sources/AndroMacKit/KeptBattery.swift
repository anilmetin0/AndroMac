// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// A phone's battery as it was last reported, for while the phone is away.
public struct KeptBattery: Codable, Equatable, Sendable {
    public var level: Int
    public var charging: Bool
    /// Until full while it charged, until empty otherwise, counted from `date`.
    public var minutesLeft: Int?
    public var date: Date

    public init(level: Int, charging: Bool, minutesLeft: Int?, date: Date = Date()) {
        self.level = level
        self.charging = charging
        self.minutesLeft = minutesLeft
        self.date = date
    }

    /// What is left of the estimate now; nil once it has run out, as nobody knows what came after.
    public func minutesLeft(at now: Date) -> Int? {
        minutesLeft.map { $0 - Int(max(0, now.timeIntervalSince(date)) / 60) }.flatMap { $0 > 0 ? $0 : nil }
    }
}
