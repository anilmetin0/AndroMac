// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The picture a mirrored notification may carry (PROTOCOL §5 `notification.img`).
///
/// Untrusted input: the size, the format and the pixel dimensions are checked before anything is
/// decoded, and the image is re-encoded from its pixels, so EXIF, GPS and anything appended after
/// the image data never reach the disk.
public enum NotificationImage {

    public static let maxBytes = 512 * 1024
    public static let maxBase64 = (maxBytes + 2) / 3 * 4
    /// The phone sends at most 1024 px; anything past this is not ours and is not decoded.
    public static let maxEdge = 1024

    public enum Kind: String, Sendable { case picture, avatar }

    public struct Clean: Sendable, Equatable {
        public let data: Data
        public let fileExtension: String
        public let kind: Kind
    }

    /// The `img` / `img_kind` pair, validated and re-encoded, or nil.
    public static func sanitize(base64: Any?, kind: Any?) -> Clean? {
        guard let kind = (kind as? String).flatMap(Kind.init(rawValue:)),
              let text = base64 as? String, !text.isEmpty, text.utf8.count <= maxBase64,
              let data = Data(base64Encoded: text), data.count <= maxBytes,
              let clean = reencoded(data, maxEdge: maxEdge)
        else { return nil }
        return Clean(data: clean.data, fileExtension: clean.fileExtension, kind: kind)
    }

    /// The home screen picture `WallpaperPrinter` prints: a JPEG about 700 px high, a wide one for
    /// a wallpaper that scrolls with the pages.
    public static func wallpaper(_ data: Data) -> Data? {
        guard data.count <= 1_500_000, signature(of: data) == .jpeg else { return nil }
        return reencoded(data, maxEdge: 4096)?.data
    }

    /// A song's cover from a player on this Mac, for `mac_system` (PROTOCOL §5): 1024 px, in the best quality that stays under `maxBytes`.
    public static func cover(_ data: Data) -> Data? {
        guard data.count <= 20_000_000, signature(of: data) != nil, let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxEdge] as CFDictionary)
        else { return nil }
        return [0.95, 0.9, 0.8, 0.65, 0.45].lazy.compactMap { quality -> Data? in
            let buffer = NSMutableData()
            guard let out = CGImageDestinationCreateWithData(buffer, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(out, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            return CGImageDestinationFinalize(out) && buffer.length <= maxBytes ? buffer as Data : nil
        }.first
    }

    private static func reencoded(_ data: Data, maxEdge: Int) -> (data: Data, fileExtension: String)? {
        guard let type = signature(of: data),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetType(source) as String? == type.identifier,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              (1...maxEdge).contains(width), (1...maxEdge).contains(height),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }

        let alpha = ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo)
        let out = alpha ? UTType.png : UTType.jpeg
        let buffer = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(buffer, out.identifier as CFString, 1, nil)
        else { return nil }
        let options = alpha ? nil : [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary
        CGImageDestinationAddImage(destination, image, options)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return (buffer as Data, alpha ? "png" : "jpg")
    }

    /// JPEG or PNG by magic bytes; everything else is refused before ImageIO sees it.
    static func signature(of data: Data) -> UTType? {
        if data.starts(with: [0xFF, 0xD8, 0xFF]) { return .jpeg }
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return .png }
        return nil
    }
}

/// Session-local reuse. Only a digest and the sanitized output survive a frame.
package struct ImageSlot {
    private var last: (digest: SHA256.Digest, image: NotificationImage.Clean)?
    private let limit: Int

    package init(limit: Int = NotificationImage.maxBytes) { self.limit = limit }

    package mutating func clear() { last = nil }

    package mutating func sanitize(_ raw: Any?, kind: Any?) -> NotificationImage.Clean? {
        guard let kind = kind as? String, let text = raw as? String, !text.isEmpty,
              text.utf8.count <= NotificationImage.maxBase64 else { clear(); return nil }
        let digest = SHA256.hash(data: Data(text.utf8))
        if let last, last.digest == digest, last.image.kind.rawValue == kind { return last.image }
        clear()
        guard let clean = NotificationImage.sanitize(base64: text, kind: kind) else { return nil }
        // A compressed input can expand well past the wire limit when re-encoded.
        if clean.data.count <= limit { last = (digest, clean) }
        return clean
    }
}

package struct MediaIcons {
    private var slots = [ImageSlot(), ImageSlot()]
    package init() {}

    package mutating func icon(_ raw: Any?, at index: Int) -> Data? {
        slots[index].sanitize(raw, kind: "picture")?.data
    }
}
