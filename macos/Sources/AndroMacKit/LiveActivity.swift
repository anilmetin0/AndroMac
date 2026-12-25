// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// Something under way on the phone: a timer, a route, a delivery, a download (PROTOCOL §5 `live`).
public struct LiveActivity: Equatable, Sendable {
    public enum Timer: Equatable, Sendable {
        /// `zero` is the moment the count passes 0 on this Mac's clock.
        case running(zero: Date, down: Bool)
        case paused(seconds: TimeInterval, down: Bool)
    }

    public let id: String
    public let app: String
    public let pkg: String
    public let title: String
    public let text: String
    /// The few characters Android puts in its own status bar chip.
    public let short: String
    /// 0...1; nil when there is none or its end is not known.
    public let progress: Double?
    public let indeterminate: Bool
    public let timer: Timer?
    public let actions: [NotificationAction]
    public let call: Call?
    public enum Call: String, Sendable { case ringing, ongoing }
    /// An alarm or a timer that rings on the phone until somebody stops it.
    public let alarm: Bool
    /// When the alarm or the event a `notification` announces begins.
    public let starts: Date?

    /// Untrusted: nil without an id and an app, every text clipped, numbers out of range dropped.
    public init?(_ msg: [String: Any], now: Date = Date()) {
        guard let id = msg["id"] as? String, !id.isEmpty, id.count <= 256,
              let app = msg["app"] as? String, !app.isEmpty else { return nil }
        func field(_ key: String, _ limit: Int) -> String { (msg[key] as? String ?? "").limited(to: limit) }
        self.id = id
        self.app = app.limited(to: 200)
        pkg = field("pkg", 256)
        title = field("title", 200)
        text = field("text", 200)
        short = field("short", 24)
        let percent = msg["progress"] as? Int
        progress = percent.flatMap { (0...100).contains($0) ? Double($0) / 100 : nil }
        indeterminate = percent == -1
        actions = NotificationAction.parse(msg["actions"])
        call = (msg["call"] as? String).flatMap(Call.init)
        alarm = msg["alarm"] as? Bool == true
        starts = (msg["starts_in"] as? Double).flatMap { (1...86_400_000).contains($0) ? now.addingTimeInterval($0 / 1000) : nil }

        let raw = msg["timer"] as? [String: Any]
        let down = raw?["down"] as? Bool ?? false
        // A hundred days either way: more is not a timer, and dates far out overflow the labels.
        if let ms = raw?["ms"] as? Double, abs(ms) <= 100 * 86_400_000 {
            let seconds = ms / 1000
            timer = raw?["paused"] as? Bool == true
                ? .paused(seconds: seconds, down: down)
                : .running(zero: now.addingTimeInterval(down ? seconds : -seconds), down: down)
        } else {
            timer = nil
        }
    }

    public var ticks: Bool { if case .running = timer { true } else { false } }

    /// The minutes until it begins, the one under way included; nil once it has, and for anything else.
    public func minutesLeft(at now: Date) -> Int? {
        guard let left = starts?.timeIntervalSince(now), left > 0 else { return nil }
        return max(Int(((left - 0.05) / 60).rounded(.up)), 1)
    }

    /// How often what it shows changes while it runs; nil when nothing does.
    public var step: TimeInterval? { ticks ? 1 : starts != nil ? 60 : nil }

    /// How long the running timer keeps showing what it shows at `now`; nil when nothing runs.
    public func nextTick(after now: Date) -> TimeInterval? {
        if let left = starts?.timeIntervalSince(now) {
            guard left > 0 else { return nil }
            let part = left.truncatingRemainder(dividingBy: 60)
            return part > 0.01 ? part : 60
        }
        guard case .running(let zero, let down) = timer else { return nil }
        let left = zero.timeIntervalSince(now)
        // A countdown that is over stays at 0:00: nothing left to redraw.
        if down, left <= 0 { return nil }
        let part = left - left.rounded(.down)
        return part > 0.01 ? part : 1
    }

    public var countsDown: Bool {
        switch timer {
        case .running(_, let down), .paused(_, let down): down
        case nil: false
        }
    }

    /// What the timer reads: "4:09", "1:02:03", and "0:00" once a countdown is over, as macOS's own timers stop.
    public func clock(at now: Date) -> String? {
        switch timer {
        case .none: nil
        case .paused(let seconds, _): Self.clock(seconds)
        // The small margin keeps a redraw that lands a hair early from repeating the last second.
        case .running(let zero, let down):
            Self.clock(down ? zero.timeIntervalSince(now) - 0.05 : now.timeIntervalSince(zero) + 0.05)
        }
    }

    /// Rounded down in both directions, as Android's own chronometer: rounded up, a countdown
    /// was always a second behind the phone's.
    private static func clock(_ seconds: TimeInterval) -> String {
        let n = max(Int(seconds.rounded(.down)), 0)
        return n >= 3600
            ? String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60)
            : String(format: "%d:%02d", n / 60, n % 60)
    }

    /// The menu bar's text: the phone's own chip text, else the timer, else the percentage, which
    /// the app writes in its own language ("%42" in Turkish).
    public func compact(at now: Date, percent: (Int) -> String = { "\($0)%" }) -> String {
        if !short.isEmpty { return short }
        return clock(at: now) ?? progress.map { percent(Int(($0 * 100).rounded())) } ?? ""
    }

    /// The chip's text repeats what the open card says beside it: the same words in the title or the
    /// text, the app's own name, or the count the title starts with ("2 live" next to "2 working").
    public var shortRepeats: Bool {
        guard !short.isEmpty else { return false }
        if short.localizedCaseInsensitiveCompare(app) == .orderedSame { return true }
        if " \(title) \(text)".localizedCaseInsensitiveContains(" " + short) { return true }
        let count = { (s: String) in s.split(separator: " ").first.flatMap { Int($0) } }
        return count(short) != nil && count(short) == count(title)
    }

    /// The text only says the title's end again: "Torch on" over "On".
    public var textRepeats: Bool {
        !text.isEmpty && (" " + title).lowercased().hasSuffix(" " + text.lowercased())
    }
}

/// The phone's next alarm, as its page shows it.
public enum NextAlarm {
    /// Only within a day: a bare time of day says nothing about one further ahead.
    public static func shown(_ at: Date?, now: Date = Date()) -> Date? {
        at.flatMap { (0..<86_400).contains($0.timeIntervalSince(now)) ? $0 : nil }
    }
}
