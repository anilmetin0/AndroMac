// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

/// Who follows whom when Do Not Disturb is shared between this Mac and its phones.
///
/// Each side is asked to change only when the other has just changed, and only what this Mac turned
/// on is turned off again: one the owner set on the other side by hand stays theirs. A side that has
/// followed reports its new state too, and that report asks for nothing.
public struct FocusSync: Codable, Equatable, Sendable {
    public enum Action: Equatable, Sendable { case mac(Bool), phone(String, Bool) }

    /// What each phone said last. One that was away while the Mac's changed is missing: its next word is news.
    private var phones: [String: Bool] = [:]
    private var mac = false
    /// The phone whose Do Not Disturb turned on this Mac's.
    private var macFollows: String?
    /// The phones this Mac has turned on.
    private var following: Set<String> = []

    public init() {}

    public mutating func phone(_ id: String, _ on: Bool) -> [Action] {
        let before = phones.updateValue(on, forKey: id)
        if on {
            // The Mac's ended while this phone was away.
            if !mac, following.remove(id) != nil { return [.phone(id, false)] }
            guard before != true, !mac else { return [] }
            macFollows = id
            return [.mac(true)]
        }
        // Said again, perhaps while the phone was still being told to turn it on.
        if before == false { return [] }
        following.remove(id)
        if macFollows == id {
            macFollows = nil
            return [.mac(false)]
        }
        guard before == nil, mac else { return [] }
        following.insert(id)
        return [.phone(id, true)]
    }

    public mutating func mac(_ on: Bool, connected: [String]) -> [Action] {
        guard on != mac else { return [] }
        mac = on
        guard on else {
            macFollows = nil
            let back = connected.filter(following.contains)
            following.subtract(back)
            return back.map { .phone($0, false) }
        }
        phones = phones.filter { connected.contains($0.key) || $0.value }
        let new = connected.filter { phones[$0] == false }
        following.formUnion(new)
        return new.map { .phone($0, true) }
    }

    /// The link is gone. A phone this Mac turned on ends it by itself then, and follows again when it is back.
    /// Whether it was one of those.
    @discardableResult
    public mutating func left(_ id: String) -> Bool {
        guard following.contains(id) else { return false }
        phones[id] = nil
        return true
    }

    /// Sharing ends, or this Mac quits: what was turned on for the other side goes off again.
    public mutating func stop(connected: [String]) -> [Action] {
        let actions = connected.filter(following.contains).map { Action.phone($0, false) } + (macFollows == nil ? [] : [.mac(false)])
        self = FocusSync()
        return actions
    }
}
