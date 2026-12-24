// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import CryptoKit
import Foundation
import Testing
@testable import AndroMacKit

struct FileNamesTests {
    @Test func outgoingChunksRequireCompleteReadsAndExtendTheDigest() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let full = Data(repeating: 0xA5, count: FileTransferMath.chunkSize)
        let tail = Data([0, 1, 2])
        try (full + tail).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let initial = SHA256()
        let first = await FileTransferMath.readChunk(handle, count: full.count, hash: initial)
        let partial = try #require(first)
        #expect(partial.data == full)
        #expect(initial.finalize() == SHA256.hash(data: Data()))
        let last = await FileTransferMath.readChunk(handle, count: tail.count, hash: partial.hash)
        let complete = try #require(last)
        #expect(complete.data == tail)
        #expect(complete.hash.finalize() == SHA256.hash(data: full + tail))
        try handle.seek(toOffset: UInt64(full.count))
        let short = await FileTransferMath.readChunk(handle, count: tail.count + 1, hash: partial.hash)
        #expect(short == nil)
        #expect(partial.hash.finalize() == SHA256.hash(data: full))
    }

    @Test func incomingChunksRespectSizeLimitsAndExtendTheRunningHash() async throws {
        let full = Data(repeating: 0xff, count: FileTransferMath.chunkSize)
        let tail = Data([1, 2, 3])
        let initial = SHA256()
        let first = await FileTransferMath.decodeChunk(full.base64EncodedString(), remaining: Int64(full.count), hash: initial)
        let partial = try #require(first)
        #expect(partial.data == full)
        let last = await FileTransferMath.decodeChunk(tail.base64EncodedString(), remaining: 3, hash: partial.hash)
        let complete = try #require(last)
        #expect(complete.hash.finalize() == SHA256.hash(data: full + tail))
        #expect(initial.finalize() == SHA256.hash(data: Data()))
        for raw in ["!!!!", (full + Data([1])).base64EncodedString(), (full + tail).base64EncodedString()] {
            let result = await FileTransferMath.decodeChunk(raw, remaining: .max, hash: initial)
            #expect(result == nil)
        }
        let overflow = await FileTransferMath.decodeChunk(tail.base64EncodedString(), remaining: 2, hash: initial)
        #expect(overflow == nil)
    }

    @Test func fileChunkPreservesPayloadAndFitsTheEncryptedFrame() throws {
        let id = String(repeating: "f", count: 32)
        for count in [1, 2, 3, 107, FileTransferMath.chunkSize] {
            let data = Data(repeating: 0xff, count: count)
            let body = try FileTransferMath.chunkJSON(id: id, seq: 42, data: data)
            #expect(body.count + Crypto.tagLen <= Wire.maxFrame)
            let msg = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(msg.count == 4)
            #expect(msg["t"] as? String == "file_chunk")
            #expect(msg["id"] as? String == id)
            #expect(msg["seq"] as? Int == 42)
            #expect(msg["data"] as? String == data.base64EncodedString())
        }
    }

    @Test func keepsOnlyTheLastPathComponent() {
        #expect(FileNames.sanitize("../../etc/passwd") == "passwd")
        #expect(FileNames.sanitize("C:\\x\\y.txt") == "y.txt")
        #expect(FileNames.sanitize("/tmp/photo.jpg") == "photo.jpg")
        // One Character each, and none of them equal to "/".
        #expect(FileNames.sanitize("/\u{200D}../\u{200D}.zshenv") == "zshenv")
        #expect(!FileNames.sanitize("a/\u{0301}b").unicodeScalars.contains("/"))
    }

    @Test func dropsControlCharacters() {
        #expect(FileNames.sanitize("a\u{00}b\nc\u{7F}.txt") == "abc.txt")
    }

    @Test func dropsBidiOverridesAndZeroWidthCharacters() {
        // Would read as "Invoicednammoc.pdf" with the override left in.
        #expect(FileNames.sanitize("Invoice\u{202E}fdp.command") == "Invoicefdp.command")
        #expect(FileNames.sanitize("a\u{200B}b\u{2066}.txt\u{2069}") == "ab.txt")
        #expect(FileNames.sanitize("résumé.pdf") == "résumé.pdf")
        #expect(FileNames.sanitize("👩‍👩‍👧.png") == "👩👩👧.png")      // ZWJ is Cf too; the emoji stay
    }

    @Test func fallsBackWhenNothingIsLeft() {
        #expect(FileNames.sanitize("") == "file")
        #expect(FileNames.sanitize(".") == "file")
        #expect(FileNames.sanitize("..") == "file")
        #expect(FileNames.sanitize(" ...  ") == "file")
        #expect(FileNames.sanitize("/") == "file")
        #expect(FileNames.sanitize(".hidden") == "hidden")
        #expect(FileNames.sanitize("  spaced.txt") == "spaced.txt")
    }

    @Test func capsLongNamesAndKeepsTheExtension() {
        let long = String(repeating: "a", count: 300) + ".jpg"
        let out = FileNames.sanitize(long)
        #expect(out.utf8.count == 255)
        #expect(out.hasSuffix(".jpg"))

        // Multi-byte characters are cut on a character boundary, never in the middle of a scalar.
        let turkish = String(repeating: "ş", count: 200) + ".png"
        let cut = FileNames.sanitize(turkish)
        #expect(cut.utf8.count <= 255)
        #expect(cut.hasSuffix(".png"))
        #expect(cut.dropLast(4).allSatisfy { $0 == "ş" })
    }

    @Test func partNameFitsInOnePathComponent() {
        #expect(FileNames.partName("photo.jpg", tag: "abcd1234") == ".photo.jpg.abcd1234.part")

        // A sanitized name may use all 255 bytes; the temp name around it must still fit.
        for count in [240, 241, 255] {
            let base = String(repeating: "a", count: count - 4) + ".jpg"
            let part = FileNames.partName(base, tag: "abcd1234")
            #expect(part.utf8.count <= FileNames.maxBytes)
            #expect(part.hasPrefix(".a") && part.hasSuffix(".abcd1234.part"))
        }

        // Cut on a character boundary: no replacement character from a split scalar.
        let turkish = FileNames.sanitize(String(repeating: "ş", count: 200) + ".png")
        let part = FileNames.partName(turkish, tag: "abcd1234")
        #expect(part.utf8.count <= FileNames.maxBytes)
        #expect(!part.contains("\u{FFFD}"))
    }

    @Test func collisionSuffixGoesBeforeTheExtension() {
        var taken: Set<String> = ["photo.jpg", "photo (2).jpg"]
        #expect(FileNames.unique("photo.jpg") { taken.contains($0) } == "photo (3).jpg")
        #expect(FileNames.unique("new.jpg") { taken.contains($0) } == "new.jpg")
        taken.insert("README")
        #expect(FileNames.unique("README") { taken.contains($0) } == "README (2)")
    }
}
