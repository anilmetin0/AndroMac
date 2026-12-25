// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Foundation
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

@Test func leftToTheMacApp() {
    func left(_ pkg: String, enabled: Bool = true, call: Bool = false, code: Bool = false, open: String = "ru.keepcoder.Telegram") -> Bool {
        NotificationDelivery.leftToMacApp(enabled: enabled, pkg: pkg, call: call, hasCode: code) { $0 == open }
    }
    #expect(left("org.telegram.messenger"))
    #expect(left("org.telegram.messenger", open: "com.tdesktop.Telegram"))
    #expect(!left("org.telegram.messenger", open: "net.whatsapp.WhatsApp"))
    #expect(!left("org.telegram.messenger", enabled: false))
    #expect(!left("org.telegram.messenger", call: true))
    #expect(!left("org.telegram.messenger", code: true))
    #expect(!left("com.example.app"))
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

@Test func muteDeadlines() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = Date(timeIntervalSince1970: 3600)
    #expect(Snooze.hour.end(now: now).timeIntervalSince1970 == 7200)
    #expect(Snooze.evening.end(now: now, calendar: calendar).timeIntervalSince1970 == 64800)
    #expect(Snooze.tomorrow.end(now: now, calendar: calendar).timeIntervalSince1970 == 115200)
    #expect(Snooze.indefinite.end() == .distantFuture)
}

@Test func copyableCodeAcrossTitleAndBody() {
    let code = VerificationCode.find(title: "Verification code", text: "123456")
    #expect(code == "123456")
    #expect(!NotificationDelivery.quietWhileInUse(enabled: true, phoneInUse: true, call: false, hasCode: code != nil))
    #expect(VerificationCode.find(title: "Calendar", text: "Meeting at noon") == nil)
}
