import Foundation

public enum NotificationDelivery {
    public static func cutoff(days: Int, now: Date = Date()) -> Date? {
        [1, 7, 30].contains(days) ? now.addingTimeInterval(-Double(days) * 86400) : nil
    }

    public static func quietWhileInUse(enabled: Bool, phoneInUse: Bool?, call: Bool, hasCode: Bool = false) -> Bool {
        enabled && phoneInUse == true && !call && !hasCode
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
