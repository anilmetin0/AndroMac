import AndroMacKit
import Testing

@Test func quietWhileInUse() {
    for enabled in [false, true] {
        for active in [nil, false, true] {
            #expect(!NotificationDelivery.quietWhileInUse(enabled: enabled, phoneInUse: active, call: false, hasCode: true))
            #expect(!NotificationDelivery.quietWhileInUse(enabled: enabled, phoneInUse: active, call: true))
            #expect(NotificationDelivery.quietWhileInUse(enabled: enabled, phoneInUse: active, call: false)
                == (enabled && active == true))
        }
    }
}
