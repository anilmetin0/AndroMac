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

    private enum CodingKeys: String, CodingKey { case t, level, charging, onAC = "on_ac" }

    public init?(level: Int, charging: Bool, onAC: Bool) {
        guard (0...100).contains(level) else { return nil }
        self.t = Self.type
        self.level = level
        self.charging = charging
        self.onAC = onAC
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let type = try fields.decode(String.self, forKey: .t)
        let level = try fields.decode(Int.self, forKey: .level)
        let charging = try fields.decode(Bool.self, forKey: .charging)
        let onAC = try fields.decode(Bool.self, forKey: .onAC)
        guard type == Self.type, let battery = Self(level: level, charging: charging, onAC: onAC) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid Mac battery"))
        }
        self = battery
    }
}
