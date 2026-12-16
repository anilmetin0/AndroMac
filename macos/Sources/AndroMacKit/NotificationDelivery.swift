public enum NotificationDelivery {
    public static func quietWhileInUse(enabled: Bool, phoneInUse: Bool?, call: Bool) -> Bool {
        enabled && phoneInUse == true && !call
    }
}
