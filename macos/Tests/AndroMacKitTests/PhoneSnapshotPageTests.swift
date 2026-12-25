// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Foundation
import Testing

@Test func aLinkOnlyOpensAPageWeKnow() {
    for page in PhoneSnapshot.Page.allCases { #expect(PhoneSnapshot.Page(url: page.url) == page) }
    for link in ["andromac://ring", "andromac:", "andromac:///messages", "https://messages", "file:///messages"] {
        #expect(PhoneSnapshot.Page(url: URL(string: link)!) == nil)
    }
}

@Test func anOldAndANewWidgetReadEachOthersFile() throws {
    let old = #"{"phones":[{"id":"a","name":"Pixel","level":50,"charging":true,"connected":true}]}"#
    let phone = PhoneSnapshot.Phone(id: "a", name: "Pixel", level: 50, charging: true, connected: true)
    #expect(try JSONDecoder().decode(PhoneSnapshot.self, from: Data(old.utf8)) == PhoneSnapshot(phones: [phone]))

    struct OldSnapshot: Decodable {
        struct Phone: Decodable { let id, name: String; let level: Int?; let charging, connected: Bool }
        let phones: [Phone]
    }
    var full = phone
    (full.fullAt, full.lastSeen) = (Date(), Date())
    let new = try JSONEncoder().encode(PhoneSnapshot(phones: [full], news: true))
    #expect(try JSONDecoder().decode(OldSnapshot.self, from: new).phones.first?.level == 50)
}

@Test func theWidgetIsNotReloadedForASmallMoveOfTheEstimate() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let first = PhoneSnapshot.fullAt(minutesLeft: 40, last: nil, now: now)
    #expect(first == now.addingTimeInterval(2400))
    #expect(PhoneSnapshot.fullAt(minutesLeft: 41, last: first, now: now.addingTimeInterval(120)) == first)
    #expect(PhoneSnapshot.fullAt(minutesLeft: 50, last: first, now: now) == now.addingTimeInterval(3000))
}
