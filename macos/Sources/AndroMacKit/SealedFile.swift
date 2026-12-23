// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import CryptoKit
import Foundation

/// The on-disk form of the notification and clipboard histories: AES-256-GCM under a key that
/// never touches the disk. Pure, so the one branch that can lose a user's history (reading a
/// file written before encryption) is testable.
public enum SealedFile {

    /// The history key: derived from this Mac's identity key, which lives in the Keychain, so
    /// another program running as the user can read the file but not what is in it.
    public static func key(from identity: Data) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: identity),
            info: Data("AndroMac history v1".utf8),
            outputByteCount: 32
        )
    }

    public static func seal(_ plaintext: Data, key: SymmetricKey) -> Data? {
        try? AES.GCM.seal(plaintext, using: key).combined
    }

    /// The plaintext of a sealed file with no plaintext fallback (the notification pictures were
    /// never written unsealed), or nil.
    public static func openSealed(_ data: Data, key: SymmetricKey) -> Data? {
        (try? AES.GCM.SealedBox(combined: data)).flatMap { try? AES.GCM.open($0, using: key) }
    }

    /// The plaintext, or nil when the file is neither ours nor a plain JSON file from before
    /// encryption (the next save rewrites that one sealed).
    public static func open(_ data: Data, key: SymmetricKey) -> Data? {
        if let box = try? AES.GCM.SealedBox(combined: data), let plain = try? AES.GCM.open(box, using: key) {
            return plain
        }
        // Parsed, not sniffed: a sealed file starts with a random nonce, and one in 256 of those
        // begins with "[" too.
        guard data.first == UInt8(ascii: "["), (try? JSONSerialization.jsonObject(with: data)) != nil else { return nil }
        return data
    }
}

extension SealedFile {
    /// The file's bytes, or nil when there is none. A history written before 2.0 cannot be read
    /// while the screen is locked; taking that for an empty one would overwrite it, so wait.
    package static func read(_ url: URL) async -> Data? {
        while true {
            do { return try Data(contentsOf: url) }
            catch CocoaError.fileReadNoPermission {
                do { try await Task.sleep(for: .seconds(30), tolerance: .seconds(10)) } catch { return nil }
            } catch { return nil }
        }
    }
}

/// One serial queue per history. Clear and quit must wait for older snapshots.
package final class HistoryWriter: Sendable {
    private let queue = DispatchQueue(label: "dev.andromac.history", qos: .utility)
    private let url: URL

    package init(url: URL) { self.url = url }

    package func save<Entry: Encodable & Sendable>(_ entries: [Entry], key: SymmetricKey) {
        queue.async { [url] in
            guard let plain = try? JSONEncoder().encode(entries),
                  let data = SealedFile.seal(plain, key: key) else { return }
            try? FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            // Not `.complete`: macOS refuses that class while the screen is locked, and
            // notifications keep arriving then. The content is sealed either way.
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    package func drain() { queue.sync {} }

    package func clear() {
        queue.sync { try? FileManager.default.removeItem(at: url) }
    }
}
