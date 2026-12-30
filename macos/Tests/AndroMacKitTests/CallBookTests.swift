// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Testing
@testable import AndroMacKit

struct CallBookTests {

    private func wire(_ json: String) -> [String: Any] {
        try! JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
    }

    @Test func groupsCallsInARowAndKeepsMissedOnesApart() {
        let log = CallBook.log(wire("""
            {"t":"call_log","state":"ok","calls":[
              {"addr":"0555 111 22 33","name":"Deniz","ts":1750000300000,"secs":0,"kind":"missed"},
              {"addr":"+905551112233","name":"Deniz","ts":1750000200000,"secs":61,"kind":"out"},
              {"addr":"05551112233","ts":1750000100000,"secs":5,"kind":"in"},
              {"addr":"","ts":1750000000000,"secs":0,"kind":"missed"},
              {"addr":"","ts":1749990000000,"secs":0,"kind":"missed"},
              {"addr":"+901","ts":"soon","kind":"in"},
              {"addr":"+902","ts":1,"kind":"voicemail"}]}
            """))
        #expect(log?.state == .ok)
        #expect(log?.recents.map(\.count) == [1, 2, 1, 1])
        #expect(log?.recents.map(\.kind) == [.missed, .outgoing, .missed, .missed])
        #expect(log?.recents[1].seconds == 61)
        #expect(Set(log?.recents.map(\.id) ?? []).count == 4)
    }

    @Test func readsContactsAndDropsThoseWithoutANumber() {
        let list = CallBook.contacts(wire("""
            {"t":"contacts","state":"ok","contacts":[
              {"name":"ışık","star":true,"numbers":[{"addr":"0532 444 55 66","label":"Cep"},{"addr":"x"}]},
              {"name":"İpek","numbers":[{"addr":"112"}]},
              {"name":"Irmak","numbers":[{"addr":"113"}]},
              {"name":"7/24 Servis","numbers":[{"addr":"444 0 123"}]},
              {"name":"Boş","numbers":[]},{"name":"  \\n","numbers":[{"addr":"1"}]}]}
            """))!.contacts
        #expect(list.map(\.name).prefix(4) == ["ışık", "İpek", "Irmak", "7/24 Servis"])
        #expect(list[0].starred && list[0].numbers == [.init(number: "0532 444 55 66", label: "Cep")])
        #expect(!list.contains { $0.name == "Boş" })
        let sections = CallBook.sections(Array(list.prefix(4)), locale: Locale(identifier: "tr_TR"))
        #expect(sections.map(\.id) == ["I", "İ", "#"])
        #expect(sections[0].contacts.map(\.name) == ["ışık", "Irmak"])
    }

    @Test func aRefusedListCarriesNothing() {
        #expect(CallBook.log(wire(#"{"state":"no_permission","calls":[{"addr":"1","ts":1,"kind":"in"}]}"#))?.recents.isEmpty == true)
        #expect(CallBook.contacts(wire(#"{"state":"off"}"#))?.state == .off)
        #expect(CallBook.log(wire(#"{"state":"later"}"#)) == nil)
    }

    @Test func findsWhoseNumberItIs() {
        let names = CallBook.names([.init(id: 0, name: "Deniz", starred: false, numbers: [.init(number: "0 (555) 111 22 33", label: nil)]),
                                    .init(id: 1, name: "Other", starred: false, numbers: [.init(number: "+905551112233", label: nil)])])
        #expect(CallBook.key("+90 555 111 22 33").flatMap { names[$0] } == "Deniz")
        #expect(CallBook.key("12") == nil)
    }

    @Test func suggestsWhomATypedNameMeans() {
        let people = [CallBook.Contact(id: 0, name: "Bardakçı", starred: false, numbers: [.init(number: "111 22 33", label: nil)]),
                      .init(id: 1, name: "Can Arda", starred: false, numbers: [.init(number: "+90 555 111 22 33", label: "Cep"),
                                                                              .init(number: "0555 111 22 33", label: nil),
                                                                              .init(number: "0212 555 01 20", label: "İş")])]
        // The word that starts so before the one that only holds it; the number written twice once.
        #expect(CallBook.suggestions("arda", in: people).map(\.number.number) == ["+90 555 111 22 33", "0212 555 01 20", "111 22 33"])
        #expect(CallBook.suggestions("0212", in: people).map(\.name) == ["Can Arda"])
        #expect(CallBook.suggestions("arda", in: people, limit: 1).count == 1)
        #expect(CallBook.suggestions(" ", in: people).isEmpty)
    }

    @Test func searchesNamesAndDigits() {
        #expect(CallBook.matches("den", name: "Deniz", numbers: []))
        #expect(CallBook.matches("555 11", name: nil, numbers: ["+90 (555) 111 22 33"]))
        #expect(!CallBook.matches("ali 5", name: "Deniz", numbers: ["+905551112233"]))
        #expect(CallBook.matches(" ", name: nil, numbers: []))
    }
}
