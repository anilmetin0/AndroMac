// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation

/// The phone's recent calls and contacts as the Mac reads them off the wire (PROTOCOL §5, Calls).
/// Untrusted input, treated as in `SMS`: checked, clamped, and never written to disk.
public enum CallBook {

    public static let maxCalls = 200
    public static let maxContacts = 5000
    public static let maxNumbers = 8

    public enum Kind: String, Sendable {
        case incoming = "in", outgoing = "out", missed, declined
    }

    /// One line of Recents: a call, or several in a row with the same number.
    public struct Recent: Equatable, Identifiable, Sendable {
        public let id: Int
        /// Empty when the caller withheld it.
        public let number: String
        public let name: String?
        public let date: Date
        public let seconds: Int
        public let kind: Kind
        public var count = 1

        public init(id: Int, number: String, name: String?, date: Date, seconds: Int, kind: Kind, count: Int = 1) {
            self.id = id; self.number = number; self.name = name; self.date = date
            self.seconds = seconds; self.kind = kind; self.count = count
        }
    }

    public struct Number: Equatable, Hashable, Sendable {
        public let number: String
        /// "Mobile", "Work": the phone's own words.
        public let label: String?

        public init(number: String, label: String?) { self.number = number; self.label = label }
    }

    public struct Contact: Equatable, Identifiable, Sendable {
        public let id: Int
        public let name: String
        public let starred: Bool
        public let numbers: [Number]

        public init(id: Int, name: String, starred: Bool, numbers: [Number]) {
            self.id = id; self.name = name; self.starred = starred; self.numbers = numbers
        }
    }

    public struct Section: Equatable, Identifiable, Sendable {
        /// The letter its names start with, "#" for the rest.
        public let id: String
        public var contacts: [Contact]
    }

    /// `call_log`, newest first. Nil without a known `state`.
    public static func log(_ msg: [String: Any]) -> (state: SMS.State, recents: [Recent])? {
        guard let state = SMS.state(msg["state"]) else { return nil }
        guard state == .ok else { return (state, []) }
        var recents: [Recent] = []
        for (index, entry) in (msg["calls"] as? [[String: Any]] ?? []).prefix(maxCalls).enumerated() {
            guard let number = SMS.text(entry["addr"], 32), let ts = SMS.integer(entry["ts"]),
                  let kind = (entry["kind"] as? String).flatMap(Kind.init(rawValue:)) else { continue }
            // As the Phone app lists them; a missed call never hides behind an answered one.
            if let last = recents.last, !number.isEmpty, SMS.sameNumber(last.number, number),
               (last.kind == .missed) == (kind == .missed) {
                recents[recents.count - 1].count += 1
                continue
            }
            recents.append(Recent(id: index, number: number, name: name(entry["name"]), date: SMS.date(ms: ts),
                                  seconds: Int(min(max(SMS.integer(entry["secs"]) ?? 0, 0), 864_000)), kind: kind))
        }
        return (state, recents)
    }

    /// `contacts`, in the phone's order.
    public static func contacts(_ msg: [String: Any]) -> (state: SMS.State, contacts: [Contact])? {
        guard let state = SMS.state(msg["state"]) else { return nil }
        guard state == .ok else { return (state, []) }
        let raw = (msg["contacts"] as? [[String: Any]] ?? []).prefix(maxContacts)
        return (state, raw.enumerated().compactMap { index, entry in
            guard let name = name(entry["name"]) else { return nil }
            let numbers = (entry["numbers"] as? [[String: Any]] ?? []).prefix(maxNumbers).compactMap { n -> Number? in
                guard let number = SMS.text(n["addr"], 32), number.contains(where: \.isNumber) else { return nil }
                return Number(number: number, label: SMS.text(n["label"], 24).flatMap { $0.isEmpty ? nil : $0 })
            }
            guard !numbers.isEmpty else { return nil }
            return Contact(id: index, name: name, starred: entry["star"] as? Bool ?? false, numbers: numbers)
        })
    }

    /// Under the letters of the reader's own alphabet, each letter once, in the phone's order.
    public static func sections(_ contacts: [Contact], locale: Locale = .current) -> [Section] {
        var sections: [Section] = [], places: [String: Int] = [:]
        for contact in contacts {
            let first = contact.name.first.flatMap { $0.isLetter ? String($0).uppercased(with: locale) : nil } ?? "#"
            if let place = places[first] { sections[place].contacts.append(contact) } else {
                places[first] = sections.count
                sections.append(Section(id: first, contacts: [contact]))
            }
        }
        return sections
    }

    /// What two ways of writing a number share (`SMS.sameNumber`). Nil for one too short to tell.
    public static func key(_ number: String) -> String? {
        let digits = number.filter(\.isNumber)
        return digits.count < 3 ? nil : String(digits.suffix(10))
    }

    public static func names(_ contacts: [Contact]) -> [String: String] {
        var names: [String: String] = [:]
        for contact in contacts { for n in contact.numbers { if let key = key(n.number), names[key] == nil { names[key] = contact.name } } }
        return names
    }

    /// Part of a name, or digits anywhere in a number.
    public static func matches(_ query: String, name: String?, numbers: [String]) -> Bool {
        let query = query.trimmingCharacters(in: .whitespaces)
        if query.isEmpty || name?.localizedStandardContains(query) == true { return true }
        let digits = query.filter(\.isNumber)
        guard !digits.isEmpty, !query.contains(where: \.isLetter) else { return false }
        return numbers.contains { $0.filter(\.isNumber).contains(digits) }
    }

    /// Somebody a typed name or part of a number may mean, with the one number it would go to.
    public struct Suggestion: Equatable, Identifiable, Sendable {
        public let name: String
        public let number: Number
        public var id: String { "\(name) \(number.number)" }
    }

    /// Names with a word that starts as typed come first. A number a contact holds twice, with and
    /// without the country code, comes once.
    public static func suggestions(_ typed: String, in contacts: [Contact], limit: Int = 6) -> [Suggestion] {
        let query = typed.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        var first: [Suggestion] = [], rest: [Suggestion] = [], seen = Set<String>()
        for contact in contacts where matches(query, name: contact.name, numbers: contact.numbers.map(\.number)) {
            let named = contact.name.localizedStandardContains(query), starts = named && startsWord(query, in: contact.name)
            for number in contact.numbers where named || matches(query, name: nil, numbers: [number.number]) {
                guard seen.insert("\(contact.name) \(key(number.number) ?? number.number)").inserted else { continue }
                if starts { first.append(Suggestion(name: contact.name, number: number)) } else { rest.append(Suggestion(name: contact.name, number: number)) }
            }
            if first.count >= limit { break }
        }
        return Array((first + rest).prefix(limit))
    }

    private static func startsWord(_ query: String, in name: String) -> Bool {
        name.indices.contains { at in
            (at == name.startIndex || name[name.index(before: at)] == " ")
                && name[at...].range(of: query, options: [.anchored, .caseInsensitive, .diacriticInsensitive], locale: .current) != nil
        }
    }

    private static func name(_ value: Any?) -> String? {
        SMS.text(value, 64).map(SMS.oneLine).flatMap { $0.isEmpty ? nil : $0 }
    }
}
