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

@Test func onlyAlertOnChargeTransition() {
    var cycle = ChargeCycle()
    #expect(cycle.reachedFull(level: 100, charging: true, status: "full") == false)
    #expect(cycle.reachedFull(level: 98, charging: true, status: "charging") == false)
    #expect(cycle.reachedFull(level: 100, charging: true, status: "charging") == true)
    #expect(cycle.reachedFull(level: 100, charging: true, status: "full") == false)
}
