// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

public enum NotificationDelivery {
    public static func cutoff(days: Int, now: Date = Date()) -> Date? {
        [1, 7, 30].contains(days) ? now.addingTimeInterval(-Double(days) * 86400) : nil
    }

    public static func quietWhileInUse(enabled: Bool, phoneInUse: Bool?, call: Bool, hasCode: Bool = false) -> Bool {
        enabled && phoneInUse == true && !call && !hasCode
    }

    /// Apps that notify on the Mac by themselves, by the phone's package. Every pair was read from the
    /// Mac app itself, its Homebrew cask or its maker's help pages; an unsure one costs notifications.
    static let macApps: [String: [String]] = [
        "com.whatsapp": ["net.whatsapp.WhatsApp"],
        "org.telegram.messenger": ["ru.keepcoder.Telegram", "com.tdesktop.Telegram"],
        "org.thoughtcrime.securesms": ["org.whispersystems.signal-desktop"],
        "com.discord": ["com.hnc.Discord"],
        "com.Slack": ["com.tinyspeck.slackmacgap"],
        "com.microsoft.teams": ["com.microsoft.teams2"],
        "com.microsoft.office.outlook": ["com.microsoft.Outlook"],
    ]

    /// Whether the app's own Mac version is open and shows this notification itself.
    public static func leftToMacApp(enabled: Bool, pkg: String, call: Bool, hasCode: Bool, isRunning: (String) -> Bool) -> Bool {
        enabled && !call && !hasCode && macApps[pkg]?.contains(where: isRunning) == true
    }
}

public struct ChargeCycle: Sendable {
    private var full: Bool?
    public init() {}

    public mutating func reachedFull(level: Int, charging: Bool, status: String) -> Bool {
        let wasFull = full
        if level < 100 && status != "full" { full = false }
        else if charging || status == "full" { full = true }
        return wasFull == false && full == true
    }
}

public enum Snooze: CaseIterable {
    case off, hour, evening, tomorrow, indefinite

    public func end(now: Date = Date(), calendar: Calendar = .current) -> Date {
        switch self {
        case .off: return .distantPast
        case .hour: return now.addingTimeInterval(3600)
        case .indefinite: return .distantFuture
        case .evening, .tomorrow:
            let start = self == .tomorrow ? calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now) : now
            return calendar.nextDate(after: start, matching: DateComponents(hour: self == .evening ? 18 : 8, minute: 0),
                                     matchingPolicy: .nextTime) ?? now
        }
    }

    public static var active: Bool { UserDefaults.standard.double(forKey: "muteEnd") > Date().timeIntervalSince1970 }
}
