// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import CryptoKit
import Foundation

/// File names that arrive over the wire are untrusted (docs/PROTOCOL.md §5, receiver rules).
/// Pure functions, so they can be tested without a socket.
public enum FileNames {

    /// The file system limit on one path component.
    public static let maxBytes = 255

    /// Last path component only, no control or invisible format characters, no leading dots or
    /// whitespace, at most 255 bytes of UTF-8 (the stem is cut, the extension is kept). `file`
    /// when nothing is left.
    ///
    /// Format characters (Unicode category Cf) are the bidi overrides and the zero-width ones: with
    /// U+202E, `Invoice\u{202E}fdp.command` is displayed as `Invoicednammoc.pdf`, so the extension
    /// the user reads is not the one Finder runs the file by.
    public static func sanitize(_ raw: String) -> String {
        // By scalar: a "/" followed by a joiner or an accent is one Character, and not equal to "/".
        let last = raw.unicodeScalars.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last ?? .init()
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: last.filter {
            $0.value >= 0x20 && $0.value != 0x7F && $0.properties.generalCategory != .format
        })
        var name = String(scalars)
        name = String(name.drop { $0 == "." || $0.isWhitespace })
        if name.utf8.count > maxBytes {
            let (stem, ext) = splitExtension(name)
            let cutStem = cut(stem, to: maxBytes - ext.utf8.count)
            name = cutStem.isEmpty ? cut(name, to: maxBytes) : cutStem + ext
        }
        return name.isEmpty ? "file" : name
    }

    /// `photo.jpg` → `photo (2).jpg`, `photo (3).jpg`, … until `exists` says no.
    public static func unique(_ name: String, exists: (String) -> Bool) -> String {
        guard exists(name) else { return name }
        let (stem, ext) = splitExtension(name)
        // Leave room for the suffix so a name that already used the full 255 bytes still fits.
        let base = cut(stem, to: maxBytes - ext.utf8.count - 8)
        for n in 2...9999 {
            let candidate = "\(base) (\(n))\(ext)"
            if !exists(candidate) { return candidate }
        }
        return "\(base) (\(UUID().uuidString.prefix(8)))\(ext)"
    }

    /// The hidden temp file a download is written to: `.<name>.<tag>.part`. The name is cut so the
    /// whole component stays within 255 bytes; only the final file keeps the full sanitized name.
    public static func partName(_ name: String, tag: String) -> String {
        let fixed = ".".utf8.count + ".\(tag).part".utf8.count
        return ".\(cut(name, to: maxBytes - fixed)).\(tag).part"
    }

    /// `("photo", ".jpg")`; a name without a dot has an empty extension.
    static func splitExtension(_ name: String) -> (stem: String, ext: String) {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return (name, "") }
        return (String(name[..<dot]), String(name[dot...]))
    }

    /// Truncates on a character boundary so no scalar is split in half.
    private static func cut(_ text: String, to bytes: Int) -> String {
        var out = ""
        for c in text {
            if out.utf8.count + c.utf8.count > bytes { break }
            out.append(c)
        }
        return out
    }
}

/// The numbers of PROTOCOL §5: 512 KiB chunks, up to 8 in flight, files up to 4 GiB.
public enum FileTransferMath {

    public static let chunkSize = 524_288
    public static let maxFileSize: Int64 = 4 << 30

    /// How many chunks may be on the wire before an ack comes back.
    ///
    /// It used to be one, which made every 512 KiB cost a full round trip: on a home Wi-Fi network
    /// with 15 ms between the two devices that is a hard ceiling of about 30 MB/s no matter how
    /// fast the link is, and most of the time both radios sat idle waiting for each other. Eight
    /// keeps 4 MiB in flight, which fills a normal Wi-Fi link, and still bounds what an unacked
    /// sender can push at a phone. The receiver is unchanged: chunks are written strictly in order,
    /// which TCP already guarantees, and every one of them is still acked.
    public static let window = 8

    /// Advance the digest only on a complete read. A short read means the offered file changed.
    @concurrent
    package static func readChunk(_ handle: FileHandle, count: Int, hash: SHA256) async
        -> (data: Data, hash: SHA256)? {
        guard let data = try? handle.read(upToCount: count), data.count == count else { return nil }
        var next = hash
        next.update(data: data)
        return (data, next)
    }

    /// Decode and hash a candidate chunk without touching the receiver's file or live state.
    @concurrent
    package static func decodeChunk(_ raw: String, remaining: Int64, hash: SHA256) async
        -> (data: Data, hash: SHA256)? {
        guard raw.utf8.count <= ((chunkSize + 2) / 3) * 4,
              let data = Data(base64Encoded: raw), data.count <= chunkSize,
              Int64(data.count) <= remaining else { return nil }
        var next = hash
        next.update(data: data)
        return (data, next)
    }

    /// JSONEncoder writes Data as Base64 directly. Escaping slashes can exceed the frame limit.
    package static func chunkJSON(id: String, seq: Int, data: Data) throws -> Data {
        struct Chunk: Encodable {
            let t = "file_chunk"
            let id: String
            let seq: Int
            let data: Data
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return try encoder.encode(Chunk(id: id, seq: seq, data: data))
    }
}
