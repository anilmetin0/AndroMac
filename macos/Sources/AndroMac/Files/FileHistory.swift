// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// The files that came from a phone or went to one: their names and where they are, never a copy of
/// them. Sealed with `Store.historyKey` like the other histories, on this Mac only.
@MainActor
final class FileHistory: ObservableObject {
    static let shared = FileHistory()

    struct Entry: Identifiable, Codable, Equatable {
        var id = UUID()
        let path: String
        /// Finds the file after it was moved or renamed.
        let bookmark: Data?
        let size: Int64
        var date = Date()
        let sent: Bool
        let phone: String

        var name: String { (path as NSString).lastPathComponent }
    }

    private static let limit = 100
    @Published private(set) var entries: [Entry] = []
    /// Where each file is now; one that is missing was deleted or is on a drive that is not here.
    @Published private(set) var found: [UUID: URL] = [:]

    private let url = Store.folder.appendingPathComponent("files.json")
    private lazy var writer = HistoryWriter(url: url)
    /// Nothing is written before the file was read, or what came first would replace the stored list.
    private var loaded = false
    private var loading = false

    func record(_ file: URL, sent: Bool, phone: String) {
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        let entry = Entry(path: file.path, bookmark: file.mark, size: Int64(size), sent: sent, phone: phone)
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : Theme.Motion.unfold) {
            entries.removeAll { $0.path == entry.path && $0.sent == sent }
            entries.insert(entry, at: 0)
            entries = Array(entries.prefix(Self.limit))
            found[entry.id] = file
        }
        save()
    }

    /// Off the list; the file stays where it is.
    func remove(_ ids: Set<UUID>) {
        entries.removeAll { ids.contains($0.id) }
        save()
    }

    /// Only what a phone sent: a file sent from here is the user's own original.
    func trash(_ entries: [Entry]) {
        let files = Dictionary(uniqueKeysWithValues: entries.filter(canTrash).compactMap { entry in found[entry.id].map { (entry.id, $0) } })
        guard !files.isEmpty else { return }
        NSWorkspace.shared.recycle(Array(Set(files.values))) { [weak self] moved, error in
            Task { @MainActor in
                withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : Theme.Motion.unfold) {
                    self?.remove(Set(files.filter { moved[$0.value] != nil }.keys))
                }
                if let error { AppState.outsideTask { NSAlert(error: error).runModal() } }
            }
        }
    }

    func canTrash(_ entry: Entry) -> Bool { !entry.sent && found[entry.id] != nil }

    func clear() {
        entries.removeAll()
        found.removeAll()
        loaded = true
        guard !DemoMode.isOn else { return }
        writer.clear()
    }

    func load() {
        guard !DemoMode.isOn, !loaded, !loading, let key = Store.shared.historyKey else { return }
        loading = true
        let url = url
        Task {
            let stored: [Entry] = await Task.detached {
                guard let raw = await SealedFile.read(url), let data = SealedFile.open(raw, key: key) else { return [] }
                return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
            }.value
            loading = false
            // Cleared while it was being read.
            guard !loaded else { return }
            loaded = true
            let fresh = entries
            entries = Array((fresh + stored).prefix(Self.limit))
            if !fresh.isEmpty { save() }
        }
    }

    func flush() { writer.drain() }

    /// Where the files are now, when the page opens: they are the user's to move and delete.
    func locate() async {
        let wanted = entries, before = found
        found = await Task.detached {
            var found: [UUID: URL] = [:]
            for entry in wanted {
                if FileManager.default.fileExists(atPath: entry.path) {
                    found[entry.id] = URL(fileURLWithPath: entry.path)
                } else if let mark = entry.bookmark,
                          let url = URL(mark: mark, open: before[entry.id] == nil),
                          !url.pathComponents.contains(".Trash") {
                    found[entry.id] = url
                }
            }
            return found
        }.value
    }

    private func save() {
        guard !DemoMode.isOn, loaded, let key = Store.shared.historyKey else { return }
        writer.save(entries, key: key)
    }
}

extension URL {
#if APPSTORE
    private static let making: BookmarkCreationOptions = .withSecurityScope
    private static let finding: BookmarkResolutionOptions = [.withoutUI, .withoutMounting, .withSecurityScope]
#else
    private static let making: BookmarkCreationOptions = []
    private static let finding: BookmarkResolutionOptions = [.withoutUI, .withoutMounting]
#endif

    /// Finds the file again after it was moved, and in the sandbox also opens it again.
    var mark: Data? { try? bookmarkData(options: Self.making) }

    /// `open`: once for each file, as macOS counts how often a sandboxed app asks.
    init?(mark: Data, open: Bool = true) {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: mark, options: Self.finding, bookmarkDataIsStale: &stale) else { return nil }
#if APPSTORE
        if open { _ = url.startAccessingSecurityScopedResource() }
#endif
        self = url
    }
}
