// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// A log that outlives a restart: two files of at most `limit` bytes, the older one replaced when the newer is full.
/// `core/LogFile.kt` works the same.
public final class LogFile: @unchecked Sendable {
    private let now: URL, before: URL, limit: Int
    private let queue = DispatchQueue(label: "dev.andromac.log", qos: .utility)

    public init(folder: URL, limit: Int = 256_000) {
        (now, before) = (folder.appending(path: "AndroMac.log"), folder.appending(path: "AndroMac.old.log"))
        self.limit = limit
    }

    /// Never waits for the disk.
    public func add(_ line: String, at date: Date = Date()) {
        queue.async { [self] in
            let files = FileManager.default
            let data = Data("\(date.ISO8601Format()) \(line)\n".utf8)
            if let size = try? files.attributesOfItem(atPath: now.path)[.size] as? Int, size + data.count > limit {
                try? files.removeItem(at: before)
                try? files.moveItem(at: now, to: before)
            }
            if let handle = try? FileHandle(forWritingTo: now) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? files.createDirectory(at: now.deletingLastPathComponent(), withIntermediateDirectories: true)
                files.createFile(atPath: now.path, contents: data, attributes: [.posixPermissions: 0o600])
            }
        }
    }

    /// Everything kept, the oldest line first.
    public func text() -> String {
        queue.sync { [before, now].compactMap { try? String(contentsOf: $0, encoding: .utf8) }.joined() }
    }

    public func clear() {
        queue.sync { for file in [before, now] { try? FileManager.default.removeItem(at: file) } }
    }
}
