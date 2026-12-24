// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// The encrypted macOS battery report (PROTOCOL §5).
public struct MacBattery: Codable, Equatable, Sendable {
    private static let type = "mac_battery"
    private let t: String
    public let level: Int
    public let charging: Bool
    public let onAC: Bool
    /// Minutes until full while it charges, until empty otherwise; nil without an estimate.
    public let minutesLeft: Int?

    private enum CodingKeys: String, CodingKey { case t, level, charging, onAC = "on_ac", minutesLeft = "minutes_left" }

    public init?(level: Int, charging: Bool, onAC: Bool, minutesLeft: Int? = nil) {
        guard (0...100).contains(level) else { return nil }
        self.t = Self.type
        self.level = level
        self.charging = charging
        self.onAC = onAC
        self.minutesLeft = minutesLeft.flatMap(Self.estimate)
    }

    /// A usable estimate in minutes: systems report -1 or 0 while they are still working it out, and two weeks is the most a phone lasts.
    public static func estimate(_ minutes: Int) -> Int? { (1...20160).contains(minutes) ? minutes : nil }

    /// Whether the phone has to hear about it: the cable at once, a new percent along with the next
    /// ping. The estimate moves every minute; it goes with the percent, except when it first becomes known.
    public func isNews(after last: MacBattery?, withPing: Bool) -> Bool {
        guard let last else { return true }
        return withPing && level != last.level || charging != last.charging || onAC != last.onAC || (minutesLeft == nil) != (last.minutesLeft == nil)
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let type = try fields.decode(String.self, forKey: .t)
        let level = try fields.decode(Int.self, forKey: .level)
        let charging = try fields.decode(Bool.self, forKey: .charging)
        let onAC = try fields.decode(Bool.self, forKey: .onAC)
        let minutesLeft = try? fields.decodeIfPresent(Int.self, forKey: .minutesLeft)
        guard type == Self.type, let battery = Self(level: level, charging: charging, onAC: onAC, minutesLeft: minutesLeft) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid Mac battery"))
        }
        self = battery
    }
}
