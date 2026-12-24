// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import CryptoKit
import Foundation
import Testing
@testable import AndroMacKit

struct SealedFileTests {

    private let key = HistoryKey(secret: Data(repeating: 6, count: 32), identity: Data(repeating: 7, count: 32))

    @Test func roundTripsAndHidesTheContent() throws {
        let plain = Data(#"[{"text":"481902"}]"#.utf8)
        let sealed = try #require(SealedFile.seal(plain, key: key))
        #expect(!String(decoding: sealed, as: UTF8.self).contains("481902"))
        #expect(SealedFile.open(sealed, key: key) == plain)
    }

    @Test func readsAPlainFileFromBeforeEncryption() {
        let legacy = Data(#"[{"text":"hi"}]"#.utf8)
        #expect(SealedFile.open(legacy, key: key) == legacy)
    }

    /// What 1.x sealed under a key from the identity key still opens, and nothing new is sealed that way.
    @Test func opensWhatTheOldKeySealed() throws {
        let identity = Data(repeating: 7, count: 32), plain = Data(#"[{"text":"hi"}]"#.utf8)
        let v1 = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: identity), info: Data("AndroMac history v1".utf8), outputByteCount: 32)
        #expect(try SealedFile.open(#require(AES.GCM.seal(plain, using: v1).combined), key: key) == plain)
        let new = try #require(SealedFile.seal(plain, key: key))
        #expect(throws: (any Error).self) { try AES.GCM.open(AES.GCM.SealedBox(combined: new), using: v1) }
    }

    @Test func refusesAnotherKeyAndGarbage() throws {
        let sealed = try #require(SealedFile.seal(Data("[]".utf8), key: key))
        let other = HistoryKey(secret: Data(repeating: 8, count: 32), identity: Data(repeating: 9, count: 32))
        #expect(SealedFile.open(sealed, key: other) == nil)
        #expect(SealedFile.open(Data([1, 2, 3]), key: key) == nil)
        // A sealed file whose random nonce happens to start with "[" is still not plain JSON.
        #expect(SealedFile.open(Data("[".utf8) + sealed.dropFirst(), key: other) == nil)
    }
}

struct SealedPictureTests {
    @Test func picturesOpenOnlySealedAndOnlyWithTheirKey() throws {
        let key = HistoryKey(secret: Data(repeating: 7, count: 32), identity: Data(repeating: 7, count: 32))
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(repeating: 1, count: 100)
        let sealed = try #require(SealedFile.seal(jpeg, key: key))
        #expect(sealed != jpeg)
        #expect(SealedFile.openSealed(sealed, key: key) == jpeg)
        #expect(SealedFile.openSealed(sealed, key: HistoryKey(secret: Data(repeating: 8, count: 32), identity: Data(repeating: 8, count: 32))) == nil)
        #expect(SealedFile.openSealed(jpeg, key: key) == nil)       // an unsealed file is not read
    }
}

struct HistoryWriterTests {
    @Test func flushKeepsTheNewestSnapshotAndClearWinsOverQueuedWrites() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.json")
        let writer = HistoryWriter(url: url)
        let key = HistoryKey(secret: Data(repeating: 7, count: 32), identity: Data(repeating: 7, count: 32))
        let large = Array(repeating: String(repeating: "a", count: 65_536), count: 50)
        writer.save(large, key: key)
        writer.save(["latest"], key: key)
        writer.drain()

        let raw = try Data(contentsOf: url)
        let plain = try #require(SealedFile.openSealed(raw, key: key))
        #expect(try JSONDecoder().decode([String].self, from: plain) == ["latest"])

        writer.save(large, key: key)
        writer.clear()
        writer.drain()
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}
