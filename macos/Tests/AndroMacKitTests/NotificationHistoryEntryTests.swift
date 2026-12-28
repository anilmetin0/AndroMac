// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct NotificationHistoryEntryTests {
    @Test func legacyHistoryStillLoads() throws {
        let data = Data(#"{"id":"key","app":"Messages","pkg":"messages","title":"Hello","text":"World","date":0}"#.utf8)
        let entry = try JSONDecoder().decode(NotificationHistoryEntry.self, from: data)
        #expect(entry.id == "key")
        #expect(entry.phoneID == "key")
        #expect(entry.peer == nil)
        #expect(entry.buttons.isEmpty)
    }

    @Test func actionsAndSourcePhoneSurviveStorage() throws {
        let actions = NotificationAction.parse([["title": ""], ["title": "Approve"], ["title": "Reply", "reply": true]])
        let first = NotificationHistoryEntry(id: "same-key", app: "Messages", pkg: "messages",
                                             title: "Hello", text: "World", date: Date(), peer: "phone-one", actions: actions)
        let second = NotificationHistoryEntry(id: "same-key", app: "Messages", pkg: "messages",
                                              title: "Hello", text: "World", date: Date(), peer: "phone-two", actions: actions)
        let restored = try JSONDecoder().decode(NotificationHistoryEntry.self, from: JSONEncoder().encode(first))
        #expect(restored == first)
        #expect(restored.matchesBanner(id: "same-key", peer: "phone-one"))
        #expect(!second.matchesBanner(id: "same-key", peer: "phone-one"))
        #expect(!restored.matchesBanner(id: "removed", peer: "phone-one"))
        #expect(restored.phoneID == "same-key")
        #expect(restored.peer == "phone-one")
        #expect(restored.id != second.id)
        #expect(restored.buttons.map(\.index) == [2, 1])
        #expect(restored.buttons.map(\.reply) == [true, false])
    }

    @Test func aChatKeepsItsWaitingMessages() throws {
        let entry = NotificationHistoryEntry(id: "k", app: "Chat", pkg: "chat", title: "Deniz", text: "At the door", date: Date(), peer: "one",
                                             earlier: NotificationHistoryEntry.earlier(["Hi", 7, " ", "Are you there?"]))
        let restored = try JSONDecoder().decode(NotificationHistoryEntry.self, from: JSONEncoder().encode(entry))
        #expect(restored == entry)
        #expect(restored.allText == "Hi\nAre you there?\nAt the door")
        #expect(NotificationHistoryEntry.earlier(nil) == nil)
        #expect(NotificationHistoryEntry.earlier("Hi") == nil)
        #expect(NotificationHistoryEntry.earlier((0..<50).map(String.init))?.count == 9)
        #expect(NotificationHistoryEntry.earlier([String(repeating: "a", count: 5000)])?.first?.count == 2048)
    }

    @Test func replacementAndEvictionKeepPeerOrderAndReusedPictures() {
        func entry(_ id: String, _ peer: String, _ image: String?) -> NotificationHistoryEntry {
            NotificationHistoryEntry(id: id, app: "Mail", pkg: "mail", title: "", text: "",
                                     date: Date(timeIntervalSince1970: 1), image: image, peer: peer)
        }
        let first = entry("key", "one", "first.jpg")
        let second = entry("key", "two", "second.jpg")
        let oldest = entry("other", "two", "old.jpg")
        let history = [second, first, oldest]
        let reused = first.prepending(to: history, limit: 3)
        #expect(reused.entries == [first, second, oldest])
        #expect(reused.droppedImages.isEmpty)

        let redacted = entry("key", "one", nil)
        let replaced = redacted.prepending(to: history, limit: 3)
        #expect(replaced.entries == [redacted, second, oldest])
        #expect(replaced.droppedImages == ["first.jpg"])

        let new = entry("new", "one", nil)
        let capped = new.prepending(to: history, limit: 3)
        #expect(capped.entries == [new, second, first])
        #expect(capped.droppedImages == ["old.jpg"])
    }
}
