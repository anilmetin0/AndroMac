import AndroMacKit
import Testing
import Foundation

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

@Test func retention() {
    let now = Date()
    #expect(NotificationDelivery.cutoff(days: 0) == nil)
    for days in [1, 7, 30] {
        #expect(NotificationDelivery.cutoff(days: days, now: now) == now.addingTimeInterval(-86400 * Double(days)))
    }
}
