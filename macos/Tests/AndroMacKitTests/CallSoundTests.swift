// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Testing

struct CallSoundTests {
    @Test func readsWhereTheCallIsHeard() {
        let sound = CallSound(["allowed": true, "muted": true, "routes": [
            ["id": "phone"], ["id": "speaker", "on": true], ["id": "bluetooth0", "name": "Buds"]]])
        #expect(sound.allowed && sound.muted)
        #expect(sound.routes.map(\.kind) == [.phone, .speaker, .headphones])
        #expect(sound.routes.first(where: \.on)?.id == "speaker")
        #expect(sound.routes.last?.name == "Buds")
    }

    @Test func dropsWhatItDoesNotKnow() {
        let odd = CallSound(["routes": [["id": "tv"], ["name": "x"], ["id": "phone"], ["id": "phone"],
                                        ["id": "bluetooth0", "name": String(repeating: "a", count: 500)]]])
        #expect(!odd.allowed && !odd.muted)
        #expect(odd.routes.map(\.id) == ["phone", "bluetooth0"])
        #expect((odd.routes.last?.name.count ?? 0) <= 65)
        #expect(CallSound([:]).routes.isEmpty)
        #expect(CallSound(["routes": (0..<8).map { ["id": "bluetooth\($0)"] }]).routes.count == 5)
    }
}
