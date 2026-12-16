public enum NotificationDelivery {
    public static func quietWhileInUse(enabled: Bool, phoneInUse: Bool?, call: Bool, hasCode: Bool = false) -> Bool {
        enabled && phoneInUse == true && !call && !hasCode
    }
}
