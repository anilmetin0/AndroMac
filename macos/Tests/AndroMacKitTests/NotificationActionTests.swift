// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct NotificationActionTests {

    /// Each distinct list registers a notification category, so what the phone sends is bounded.
    @Test func keepsThreeActionsWithClippedTitles() {
        let raw: [[String: Any]] = (0..<6).map { ["title": String(repeating: "x", count: 100 + $0), "reply": $0 == 1] }
        let actions = NotificationAction.parse(raw)
        #expect(actions.count == NotificationAction.maxCount)
        #expect(actions.allSatisfy { $0.title.count == NotificationAction.maxTitle })
        #expect(actions.map(\.reply) == [true, false, false])
    }

    @Test func limitCountsOnlyUsableTitlesAndRetainsOriginalIndexes() {
        let emoji = String(repeating: "👩🏽‍💻", count: 64)
        let raw: [[String: Any]] = [
            [:], ["title": "One"], ["title": ""], ["title": 123],
            ["title": "Two"], ["title": emoji + "x", "reply": true], ["title": "Four"]
        ]
        let result = NotificationAction.parse(raw)
        #expect(result.map(\.index) == [5, 1, 4])
        #expect(result.first?.title == emoji)
        #expect(result.first?.reply == true)
        let malformed: [Any] = raw + ["not an action"]
        #expect(NotificationAction.parse(malformed).isEmpty)
    }

    /// The red and the green button of a call; a value of a later version is an ordinary button.
    @Test func knowsTheButtonsOfACall() {
        let raw: [[String: Any]] = [["title": "Decline", "call": "end"], ["title": "Text", "call": "text"], ["title": "Answer", "call": "answer"]]
        #expect(NotificationAction.parse(raw).map(\.call) == [.end, nil, .answer])
    }

    /// `notification_action` sends the index into the phone's list, so a skipped entry must not
    /// shift the ones after it.
    @Test func keepsThePhonesIndexPastSkippedEntries() {
        let raw: [[String: Any]] = [["title": ""], ["reply": true], ["title": "Reply", "reply": true], ["title": "Read"]]
        let actions = NotificationAction.parse(raw)
        #expect(actions == [NotificationAction(index: 2, title: "Reply", reply: true),
                            NotificationAction(index: 3, title: "Read", reply: false)])
        #expect(NotificationAction.parse(nil).isEmpty)
        #expect(NotificationAction.parse("junk").isEmpty)
    }

    /// Gmail's own order is Delete, Mark as read, Reply: Mail's is the other way round, and one
    /// click must never delete.
    @Test func repliesFirstAndDeletesLast() {
        let raw: [[String: Any]] = [["title": "Delete", "deletes": true], ["title": "Read"], ["title": "Reply", "reply": true]]
        let actions = NotificationAction.parse(raw)
        #expect(actions.map(\.index) == [2, 1, 0])
        #expect(NotificationAction.oneClick(actions)?.index == 2)
        #expect(NotificationAction.oneClick(NotificationAction.parse([raw[0], raw[1]]))?.index == 1)
        #expect(NotificationAction.oneClick(NotificationAction.parse([raw[0]])) == nil)
    }

    /// e-Devlet asks "Vazgeç" or "Onayla": Vazgeç alone was the banner's button.
    @Test func aQuestionShowsBothAnswers() {
        for titles in [["Vazgeç", "Onayla"], ["Onayla", "REDDET"], ["No", "Yes"], ["İptal"], ["HAYIR", "EVET"]] {
            #expect(NotificationAction.oneClick(NotificationAction.parse(titles.map { ["title": $0] })) == nil, "\(titles)")
        }
        for titles in [["Okundu", "Yanıtla"], ["Note", "Share"], ["Onayla"], ["İptalleri gör"]] {
            #expect(NotificationAction.oneClick(NotificationAction.parse(titles.map { ["title": $0] }))?.title == titles[0])
        }
    }

    /// Samsung's "Call recorded": its first button moves the recording to the trash, and was the banner's only one.
    @Test func theButtonTheTextNamesComesFirst() {
        let raw = [["title": "Çöp Kutusuna taşı"], ["title": "Kayıtlara git"], ["title": "Özetle"]]
        let actions = NotificationAction.parse(raw)
        #expect(actions.map(\.index) == [1, 2, 0])
        #expect(NotificationAction.named(in: "Aramayı hızlıca incelemek için Özetle öğesine dokunun.", first: actions).map(\.index) == [2, 1, 0])
        #expect(NotificationAction.named(in: "Kayıt kaydedildi.", first: actions) == actions)
        for (text, titles) in [("Your payment of $80 is due", ["Details", "Pay"]), ("Allowed from Chrome", ["Open", "Allow"]),
                               ("Pay attention to this", ["Details", "Pay"]), ("Do not approve it", ["Details", "Approve"])] {
            let two = NotificationAction.parse(titles.map { ["title": $0] })
            #expect(NotificationAction.named(in: text, first: two) == two, "\(text)")
        }
        let summary = NotificationAction.parse([["title": "Go to recordings"], ["title": "Summarize"]])
        #expect(NotificationAction.named(in: "To review the call, tap “Summarize”.", first: summary).first?.title == "Summarize")
        #expect(NotificationAction.oneClick(NotificationAction.parse([["title": "Move to Trash"]])) == nil)
        let mail = NotificationAction.parse([["title": "Reply", "reply": true], ["title": "Read"]])
        #expect(NotificationAction.named(in: "Read this first", first: mail) == mail)
    }

    @Test func readsAHistoryWrittenBeforeDeletes() throws {
        let old = Data(#"[{"index":1,"title":"Read","reply":false}]"#.utf8)
        #expect(try JSONDecoder().decode([NotificationAction].self, from: old) == [NotificationAction(index: 1, title: "Read", reply: false)])
    }

    /// Turkish titles did not fit side by side: they wrap, and one wider than the card gets its own line.
    @Test func buttonsWrapLikeWords() {
        #expect(ButtonLines.split([], room: 100, gap: 4).isEmpty)
        #expect(ButtonLines.split([48, 48], room: 100, gap: 4) == [0..<2])
        #expect(ButtonLines.split([48, 49], room: 100, gap: 4) == [0..<1, 1..<2])
        #expect(ButtonLines.split([30, 140, 30, 30], room: 100, gap: 4) == [0..<1, 1..<2, 2..<4])
    }
}
