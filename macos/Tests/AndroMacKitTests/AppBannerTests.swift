// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import CryptoKit
import Foundation
import Testing

@Suite struct AppBannerTests {
    private let key = HistoryKey(secret: Data(repeating: 1, count: 64), identity: Data(repeating: 2, count: 32))

    @Test func aPackageBecomesABundleIdentifier() {
        #expect(AppBanner.bundleID(for: "com.google.android.gm") == "dev.andromac.banner.com.google.android.gm")
        #expect(AppBanner.bundleID(for: "com.a_b.c") == "dev.andromac.banner.com.a-b.c")
        for bad in ["", "gm", "../x.y", "a..b", "a/b.c", "com.a-b", "com.ünal", "a b.c", ".a.b", String(repeating: "a.", count: 120)] {
            #expect(AppBanner.bundleID(for: bad) == nil, "\(bad)")
        }
    }

    @Test func aLabelBecomesAFileName() {
        #expect(AppBanner.fileName(for: "Gmail") == "Gmail")
        #expect(AppBanner.fileName(for: "Ziraat Mobil") == "Ziraat Mobil")
        #expect(AppBanner.fileName(for: "../../evil") == "evil")
        #expect(AppBanner.fileName(for: "a/b:c\n") == "abc")
        #expect(AppBanner.fileName(for: " .. ") == nil)
        #expect(AppBanner.fileName(for: String(repeating: "x", count: 90))?.count == 48)
    }

    private let buttons: [AppBanner.Button] = [.init(id: "a0", title: "Reply", kind: .reply), .init(id: "a1", title: "Mark as read")]

    @Test func aTicketOpensOnlyWithThisMacsKey() throws {
        let ticket = try #require(BannerTicket.seal(["id": "0|a|1", "pkg": "a.b", "hasActions": true], buttons: buttons, key: key))
        let info = try #require(BannerTicket.open(ticket, action: "open", typed: false, key: key))
        #expect(info["id"] as? String == "0|a|1")
        #expect(info["hasActions"] as? Bool == true)

        let other = HistoryKey(secret: Data(repeating: 3, count: 64), identity: Data(repeating: 4, count: 32))
        #expect(BannerTicket.open(ticket, action: "open", typed: false, key: other) == nil)
        var bytes = try #require(Data(base64Encoded: ticket))
        bytes[bytes.count / 2] ^= 1
        #expect(BannerTicket.open(bytes.base64EncodedString(), action: "open", typed: false, key: key) == nil)
        #expect(BannerTicket.open("", action: "open", typed: false, key: key) == nil)
    }

    @Test func aTicketIsGoodForItsOwnButtonsOnly() throws {
        let ticket = try #require(BannerTicket.seal(["id": "x"], buttons: buttons, key: key))
        func opens(_ action: String, _ typed: Bool) -> Bool { BannerTicket.open(ticket, action: action, typed: typed, key: key) != nil }
        #expect(opens("a0", true) && opens("a0", false) && opens("a1", false) && opens("open", false))
        #expect(!opens("a1", true) && !opens("open", true) && !opens("a2", false) && !opens("andromac.fill", false))
    }

    /// A history is sealed with the same key and must not pass for a ticket.
    @Test func aSealedHistoryIsNoTicket() throws {
        for plain in [#"[{"id":"x"}]"#, #"{"id":"x"}"#] {
            let sealed = try #require(SealedFile.seal(Data(plain.utf8), key: key))
            #expect(BannerTicket.open(sealed.base64EncodedString(), action: "open", typed: false, key: key) == nil)
        }
    }

    @Test func commandsSurviveThePipe() throws {
        let banner = AppBanner(id: "p/1", title: "Ayşe", body: "a + b\nc", thread: "p", sound: "", quiet: false, picture: nil,
                               category: "c", buttons: [.init(id: "a0", title: "Yanıtla", kind: .reply)], send: "Gönder", ticket: "t")
        let commands: [AppBanner.Command] = [.show(banner), .remove("p/2"), .removeAll, .ask]
        #expect(try JSONDecoder().decode([AppBanner.Command].self, from: JSONEncoder().encode(commands)) == commands)
    }
}
