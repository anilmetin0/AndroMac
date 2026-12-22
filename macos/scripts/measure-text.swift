// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

// Run from the repository root with the command in docs/PERF.md.
import Foundation

@main
enum MeasureText {
    static func measure(_ name: String, iterations: Int, _ work: (Int) -> Int) {
        var samples = [Double]()
        var expected: Int?
        for _ in 0..<8 {
            let start = DispatchTime.now().uptimeNanoseconds
            var checksum = 0
            for i in 0..<iterations { checksum += work(i) }
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            if let expected { precondition(checksum == expected) }
            expected = checksum
            samples.append(Double(elapsed) / Double(iterations) / 1000)
        }
        print(name, samples.dropFirst().sorted()[3], "µs/op", "checksum", expected!)
    }

    static func main() throws {
        let clips = [String(repeating: "İstanbul hava güzel. ", count: 2000), String(repeating: "a", count: 65536)]
        measure("Clipboard JSON", iterations: 100) { i in
            try! ClipboardMessage(clips[i % 2], timestamp: 1730000000000).json().count
        }
        let longClips = [String(repeating: "İstanbul ", count: 7200), String(repeating: "👩🏽‍💻", count: 8192)]
        measure("Long Unicode clipboard JSON", iterations: 60) { i in
            try! ClipboardMessage(longClips[i % 2], timestamp: 1730000000000).json().count
        }
        let texts = ["Arkadaşlar yarın dışarıda buluşalım mı?", "Your login code is 123456",
                     "See https://example.com", "Merhaba nasılsın? 😃"]
        measure("Verification code", iterations: 4000) { VerificationCode.find(in: texts[$0 % 4])?.utf8.count ?? 0 }
        measure("Web link", iterations: 1000) { WebLink.find(in: texts[$0 % 4])?.absoluteString.utf8.count ?? 0 }
        let notice = "Code 458294\n" + String(repeating: "İstanbul toplantısı, yarın saat 12. ", count: 50)
            + " https://example.org"
        let links = String(repeating: "https://example.org \n", count: 2900)
        measure("Early code", iterations: 40) { _ in VerificationCode.find(in: notice)?.utf8.count ?? 0 }
        measure("Late link", iterations: 40) { _ in WebLink.find(in: notice)?.absoluteString.utf8.count ?? 0 }
        measure("Many links", iterations: 4) { _ in WebLink.find(in: links)?.absoluteString.utf8.count ?? 0 }

        let rows = (0..<200).map {
            ["id": $0, "ts": 123456, "status": "received",
             "body": String(repeating: "Merhaba dünya ", count: 100)] as [String: Any]
        }
        let data = try JSONSerialization.data(withJSONObject: ["messages": rows, "state": "ok", "thread": 1])
        measure("SMS JSON", iterations: 35) { _ in
            let message = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
            return SMS.messages(message)!.messages.count
        }
    }
}
