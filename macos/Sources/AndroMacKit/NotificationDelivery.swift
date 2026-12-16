import Foundation

public enum NotificationDelivery {
    public static func cutoff(days: Int, now: Date = Date()) -> Date? {
        [1, 7, 30].contains(days) ? now.addingTimeInterval(-Double(days) * 86400) : nil
    }

    public static func quietWhileInUse(enabled: Bool, phoneInUse: Bool?, call: Bool, hasCode: Bool = false) -> Bool {
        enabled && phoneInUse == true && !call && !hasCode
    }
}
