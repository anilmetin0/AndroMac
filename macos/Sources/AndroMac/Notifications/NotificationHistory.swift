// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Foundation
import SwiftUI

/// The local history of notifications received from the phone.
///
/// Privacy: kept under Application Support, on this Mac only, sealed with a key derived from the
/// Keychain identity (`SealedFile`); it is sent nowhere.
/// Capped at [limit]; the user can clear it with a single click.
/// The history is deleted when every phone is forgotten, and on Reset.
///
/// A notification's picture (PROTOCOL §5 `img`) sits next to it in `images/`: re-encoded without
/// metadata, sealed with the same key as the history, owner-only (0600 in a 0700 folder), and
/// deleted with its entry when the entry is replaced, pruned past [limit] or cleared.
@MainActor
final class NotificationHistory: ObservableObject {

    static let shared = NotificationHistory()

    typealias Entry = NotificationHistoryEntry

    private let limit = 200
    private let fileURL: URL
    private let writer: HistoryWriter
    private let imagesURL: URL

    @Published private(set) var entries: [Entry] = [] {
        didSet {
            cachedStacks = nil
            endSearch()
            if entries.count < oldValue.count { NotificationRow.Words.forget() }
        }
    }

    /// Notifications that came one after another from the same app, newest first: one stack of cards.
    struct Stack: Identifiable {
        var entries: [Entry]
        /// The oldest one's, so it stays while newer ones arrive on top or are cleared.
        var id: String { entries[entries.count - 1].id }
        var top: Entry { entries[0] }
        var ids: Set<String> { Set(entries.map(\.id)) }
    }

    /// A stack's title or one of its cards, for a list that names each card by itself. Nested by stack, a card
    /// whose stack changed around it was made anew, and the reply being typed in it was gone.
    struct StackRow: Identifiable {
        let stack: Stack
        /// The stack's place in the list.
        let place: Int
        /// The card's place in its stack; nil for the title over an open one.
        let index: Int?
        var id: String { index.map { stack.entries[$0].id } ?? "title/" + stack.id }

        static func list(_ stacks: [Stack], open: (Stack) -> Bool) -> [StackRow] {
            stacks.enumerated().flatMap { place, stack in
                (open(stack) ? [nil] + stack.entries.indices.map(Optional.some) : [0]).map { StackRow(stack: stack, place: place, index: $0) }
            }
        }
    }

    /// When the list was last looked at, in the window or the panel.
    @Published private(set) var seen: Date = {
        if DemoMode.isOn { return Date() }      // a demo touches none of the user's settings
        if let saved = UserDefaults.standard.object(forKey: "notificationsSeen") as? Date { return saved }
        // The first launch with a count: what is already listed is not new.
        UserDefaults.standard.set(Date(), forKey: "notificationsSeen")
        return Date()
    }()

    /// New since then: the number beside Notifications in the sidebar.
    var unseen: Int { entries.count { $0.date > seen } }

    func markSeen() {
        guard unseen > 0 else { return }
        seen = Date()
        if !DemoMode.isOn { UserDefaults.standard.set(seen, forKey: "notificationsSeen") }
    }

    private var cachedStacks: [Stack]?
    /// The day's cut moves on its own, so the stacks are worked out again now and then.
    private var stacksAt = Date.distantPast

    var menuStacks: [Stack] {
        if let cachedStacks, Date().timeIntervalSince(stacksAt) < 600 { return cachedStacks }
        // The panel's cards. It is for what is new: the last day, older ones stay in the window's history.
        // Only notifications that came one after another from the same app stack, as a burst
        // of messages does; the same app hours apart is a separate card.
        let since = Date().addingTimeInterval(-24 * 3600)
        let out = Self.stacks(entries.prefix(50).filter { $0.date >= since })
        cachedStacks = out
        stacksAt = Date()
        return out
    }

    static func stacks(_ entries: [Entry]) -> [Stack] {
        var out: [Stack] = []
        var lastKey: String?
        for entry in entries {
            let key = entry.pkg.isEmpty ? entry.app : entry.pkg
            if key == lastKey {
                out[out.count - 1].entries.append(entry)
            } else {
                out.append(Stack(entries: [entry]))
            }
            lastKey = key
        }
        return out
    }

    // Indices are valid only until the next history edit. Keep copies only during search.
    private var searchTexts: [Int: HistorySearch.Text] = [:]

    func endSearch() { searchTexts.removeAll() }

    func matching(_ query: String, app: String?) -> [Entry] {
        let q = HistorySearch.key(query.trimmingCharacters(in: .whitespaces))
        guard !q.isEmpty else {
            endSearch()
            guard let app else { return entries }
            return entries.filter { $0.app == app }
        }
        let search = HistorySearch(q)
        return entries.enumerated().compactMap { index, entry in
            if let app, entry.app != app { return nil }
            if HistorySearch.key(entry.app).contains(q) || HistorySearch.key(entry.title).contains(q) { return entry }
            if let text = searchTexts[index] { return search.matches(text) ? entry : nil }
            let text = HistorySearch.Text(lowercasing: entry.allText)
            searchTexts[index] = text
            return search.matches(text) ? entry : nil
        }
    }

    @Published private(set) var activeIDs: Set<String> = []
    private var saveTask: Task<Void, Never>?
    /// Nothing is written before the file was read: a save before that would replace the stored
    /// history with only what arrived since launch.
    @Published private(set) var loaded = false

    struct Reveal {
        let token = UUID()
        let id: String
        let peer: String
    }
    @Published var reveal: Reveal?
    func prune() {
        guard let cutoff = NotificationDelivery.cutoff(days: UserDefaults.standard.integer(forKey: "notificationDays")) else { return }
        let expired = Set(entries.lazy.filter { $0.date <= cutoff }.map(\.id))
        if !expired.isEmpty { remove(ids: expired) }
    }

    private var loadTask: Task<Void, Never>?

    private init() {
        // Application Support ignores HOME, so a demo run touches none of this (see `save`).
        fileURL = Store.folder.appendingPathComponent("history.json")
        writer = HistoryWriter(url: fileURL)
        imagesURL = fileURL.deletingLastPathComponent().appendingPathComponent("images", isDirectory: true)
        load()
    }

    func contains(id: String, title: String, text: String, actions: [NotificationAction], earlier: [String]?) -> Bool {
        entries.contains { $0.id == id && $0.title == title && $0.text == text && $0.buttons == actions && $0.earlier == earlier }
    }

    /// The picture of an entry already shown for this notification key, if any.
    func image(forID id: String) -> String? {
        entries.first { $0.id == id }?.image
    }

    /// The app of an entry already shown for this notification key, if any.
    func package(forID id: String) -> String? {
        entries.first { $0.id == id }?.pkg
    }

    /// Thumbnail workers need only the immutable image directory and the store's locked key.
    nonisolated func imageData(named name: String?) -> Data? {
        guard let url = name.flatMap(imageURL(named:)), let key = Store.shared.historyKey else { return nil }
        return (try? Data(contentsOf: url)).flatMap { SealedFile.openSealed($0, key: key) }
    }

    private nonisolated func imageURL(named name: String) -> URL? {
        // The name comes from our own sealed file, but a path must never climb out of `images/`.
        guard !name.isEmpty, !name.contains("/"), !name.hasPrefix(".") else { return nil }
        return imagesURL.appendingPathComponent(name)
    }

    /// Writes a validated picture, sealed, and returns its file name, or nil (demo, key not loaded,
    /// disk error).
    func saveImage(_ image: NotificationImage.Clean) -> String? {
        guard !DemoMode.isOn, let key = Store.shared.historyKey,
              let sealed = SealedFile.seal(image.data, key: key) else { return nil }
        let name = UUID().uuidString + "." + image.fileExtension
        let fm = FileManager.default
        try? fm.createDirectory(at: imagesURL, withIntermediateDirectories: true,
                                attributes: [.posixPermissions: 0o700])
        let ok = fm.createFile(
            atPath: imagesURL.appendingPathComponent(name).path, contents: sealed,
            attributes: [.posixPermissions: 0o600, .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        )
        return ok ? name : nil
    }

    /// The web address in the entry's text, for the Open link button (WebLink).
    static func link(_ entry: Entry) -> URL? { WebLink.find(in: entry.title + "\n" + entry.text) }

    // Mutating a @Published set notifies every observer even if membership stays the same.
    func markActive(_ id: String) {
        if !activeIDs.contains(id) { activeIDs.insert(id) }
    }

    func markInactive(_ id: String) {
        if activeIDs.contains(id) { activeIDs.remove(id) }
        cleared[id] = nil
    }

    func disconnected(_ peer: String) {
        activeIDs.subtract(entries.filter { $0.peer == peer }.map(\.id))
    }

    func add(_ entry: Entry, silent: Bool = false) {
        var current = entries
        // Replace legacy, unscoped entries when the phone replays them with routing metadata.
        if entry.peer != nil, let index = current.firstIndex(where: { $0.peer == nil && $0.id == entry.phoneID }) {
            let old = current[index]
            current[index] = Entry(id: old.id, app: old.app, pkg: old.pkg, title: old.title,
                                   text: old.text, date: old.date, image: old.image, peer: entry.peer)
        }
        // A silent update of one already listed (the replay on every reconnect, a picture that
        // arrived late) changes it in place: it keeps its time and its row, so the list does not
        // jump and an old notification does not come back as "now".
        if silent, let index = current.firstIndex(where: { $0.id == entry.id }) {
            let old = current[index]
            current[index] = Entry(id: entry.phoneID, app: entry.app, pkg: entry.pkg, title: entry.title,
                                   text: entry.text, date: old.date, image: entry.image, peer: entry.peer, actions: entry.actions, earlier: entry.earlier)
            guard current[index] != entries[index] else { return }
            entries = current
            if let image = old.image, image != entry.image { deleteImages([image]) }
            scheduleSave()
            return
        }
        // When the same notification is updated (same key), the new one replaces the old.
        let (updated, dropped) = entry.prepending(to: current, limit: limit)
        entries = updated
        let remaining = activeIDs.intersection(updated.map(\.id))
        if remaining.count != activeIDs.count { activeIDs = remaining }
        deleteImages(dropped)
        NotificationPicture.warm(updated.prefix(1))
        scheduleSave()
    }

    /// What was cleared here while the phone still has it, by entry id. Every reconnect replays the
    /// phone's notifications, and a cleared one came back as "now".
    /// shortcut: kept in memory, so a restart of the app forgets it; store it with the history if that shows.
    private var cleared: [String: Int] = [:]

    /// Shown as a banner only, as this app keeps no history: each reconnect replays it, and it came back as "now".
    func shownOnly(id: String, title: String, text: String) { cleared[id] = Self.mark(title, text) }

    /// Listed here, and the phone it came from no longer has it.
    func isGone(_ id: String) -> Bool {
        !activeIDs.contains(id) && entries.contains { $0.id == id && !replaying.contains($0.peer ?? "") }
    }

    /// Phones that have just connected: what they still have is on its way.
    private var replaying: Set<String> = []

    func connected(_ peer: String) {
        replaying.insert(peer)
        Task {
            try? await Task.sleep(for: .seconds(5))
            replaying.remove(peer)
        }
    }

    /// A replay of something cleared here. Changed content is news again.
    func wasCleared(id: String, title: String, text: String) -> Bool { cleared[id] == Self.mark(title, text) }

    /// A hash, so nothing of what was cleared stays readable in memory.
    private static func mark(_ title: String, _ text: String) -> Int { [title, text].hashValue }

    /// Remove a card or its entire stack in one update. The phone keeps its own copies.
    func remove(ids: Set<String>) {
        var images = Set<String>()
        entries.removeAll { entry in
            guard ids.contains(entry.id) else { return false }
            cleared[entry.id] = Self.mark(entry.title, entry.text)
            if let image = entry.image { images.insert(image) }
            return true
        }
        if !activeIDs.isDisjoint(with: ids) { activeIDs.subtract(ids) }
        deleteImages(images)
        scheduleSave()
    }

    /// A forgotten phone's entries. Those from before entries named their phone stay.
    func forget(peer: String) {
        remove(ids: Set(entries.lazy.filter { $0.peer == peer }.map(\.id)))
        cleared = cleared.filter { !$0.key.hasPrefix(peer + "/") }
    }

    private func deleteImages(_ names: Set<String>) {
        guard !DemoMode.isOn else { return }
        for url in names.compactMap(imageURL(named:)) { try? FileManager.default.removeItem(at: url) }
    }

    /// After the load: files no entry points at (an entry dropped by the merge or the cap, a quit
    /// before the history was written) are deleted.
    private func sweepImages() {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: imagesURL.path)) ?? []
        deleteImages(Set(files).subtracting(entries.compactMap(\.image)))
    }

    /// Clear, Forget all and Reset: the file is deleted rather than rewritten, which works even before the key is loaded.
    func clear() {
        cleared = Store.shared.isPaired
            ? Dictionary(entries.map { ($0.id, Self.mark($0.title, $0.text)) }) { first, _ in first } : [:]
        entries.removeAll()
        activeIDs.removeAll()
        saveTask?.cancel(); saveTask = nil
        loadTask?.cancel(); loadTask = nil
        loaded = true
        guard !DemoMode.isOn else { return }
        writer.clear()
        try? FileManager.default.removeItem(at: imagesURL)
    }

    /// Reads the file once the identity key is in memory; until then it does nothing, and
    /// Server.start calls it again after loading the identity off the main thread. The decrypt and
    /// decode run detached. Entries added meanwhile stay on top.
    func load() {
        guard !DemoMode.isOn, !loaded, loadTask == nil, let key = Store.shared.historyKey else { return }
        let url = fileURL
        loadTask = Task {
            let decoded: [Entry]? = await Task.detached {
                guard let raw = await SealedFile.read(url),
                      let data = SealedFile.open(raw, key: key) else { return nil }
                return try? JSONDecoder().decode([Entry].self, from: data)
            }.value
            guard !Task.isCancelled else { return }
            loadTask = nil
            loaded = true
            let fresh = entries
            if let decoded {
                entries = fresh + decoded.filter { old in
                    !fresh.contains { $0.id == old.id || (old.peer == nil && $0.phoneID == old.id) }
                }
                if entries.count > limit { entries.removeLast(entries.count - limit) }
            }
            sweepImages()
            prune()
            NotificationPicture.warm(entries)
            if !fresh.isEmpty { scheduleSave() }        // what arrived before the load was not saved
        }
    }

    /// Delays the write by 1 s and coalesces: a flood of notifications used to re-encode the whole
    /// list and write it to disk on every message. [flush] drains it on quit.
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    /// Push the pending write to disk immediately (on app quit and when clearing).
    func flush() {
        saveTask?.cancel()
        saveTask = nil
        save()
        writer.drain()
    }

    /// Sealed with `Store.historyKey`, so the file is useless to anything without the Keychain.
    /// Never in a demo: its seeded entries would replace the user's real history.
    private func save() {
        guard !DemoMode.isOn, loaded, let key = Store.shared.historyKey else { return }
        writer.save(entries, key: key)
    }
}
