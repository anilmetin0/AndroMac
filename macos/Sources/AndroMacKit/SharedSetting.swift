// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// The switches the phone and the Mac both have (PROTOCOL §5 `settings`). The raw value is the name on the wire.
public enum SharedSetting: String, CaseIterable, Sendable {
    case notifications, clipboard, media, live, battery, files, remote
    /// The phone dials by itself. Off: only after Connect, on either side.
    case autoConnect = "auto_connect"

    /// Until somebody moves it. The way in from other networks (§7) is the one that has to be asked for.
    public var byDefault: Bool { self != .remote }
}

public struct SettingState: Equatable, Sendable {
    public var on: Bool
    /// When the user last moved it, in ms; 0 if never.
    public var changed: Int64

    public init(on: Bool, changed: Int64) {
        self.on = on
        self.changed = changed
    }

    public init?(_ raw: Any?) {
        guard let raw = raw as? [String: Any], let on = raw["on"] as? Bool, let ts = SMS.integer(raw["ts"]), ts >= 0 else { return nil }
        self.init(on: on, changed: ts)
    }

    public var json: [String: Any] { ["on": on, "ts": changed] }

    /// Moved here, by hand: newer than what it replaces even if the other device's clock is ahead.
    public func moved(to on: Bool, now: Int64) -> SettingState {
        SettingState(on: on, changed: max(now, changed + 1))
    }

    /// The newer change counts on both devices. Off on either already meant off, so it settles a tie.
    public func merged(with other: SettingState) -> SettingState {
        if other.changed != changed { return other.changed > changed ? other : self }
        return other.on ? self : other
    }
}
