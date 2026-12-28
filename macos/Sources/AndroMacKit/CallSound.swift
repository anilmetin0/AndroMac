// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

/// Where a call on the phone is heard, and whether this Mac may change it (PROTOCOL §5 `call_audio`).
public struct CallSound: Equatable, Sendable {
    public struct Route: Equatable, Identifiable, Sendable {
        public enum Kind: Sendable { case phone, speaker, headphones }
        public let id: String
        public let kind: Kind
        /// Of headphones, when the phone may say it.
        public let name: String
        public let on: Bool
    }

    /// Android lets AndroMac change the sound of a call, which the user turns on from the Mac.
    public let allowed: Bool
    public let muted: Bool
    /// Empty while there is no call.
    public let routes: [Route]

    /// Untrusted: a route that is none of the known ones is dropped, names are clipped, five fit on the card.
    public init(_ msg: [String: Any]) {
        allowed = msg["allowed"] as? Bool ?? false
        muted = msg["muted"] as? Bool ?? false
        var seen = Set<String>()
        routes = Array((msg["routes"] as? [[String: Any]] ?? []).prefix(8).compactMap { route -> Route? in
            guard let id = route["id"] as? String, id.count <= 16, seen.insert(id).inserted,
                  let kind: Route.Kind = id == "phone" ? .phone : id == "speaker" ? .speaker : id.hasPrefix("bluetooth") ? .headphones : nil
            else { return nil }
            return Route(id: id, kind: kind, name: (route["name"] as? String ?? "").limited(to: 64), on: route["on"] as? Bool ?? false)
        }.prefix(5))
    }
}
