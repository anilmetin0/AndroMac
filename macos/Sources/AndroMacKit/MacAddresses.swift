// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Network

/// The encrypted macOS address announcement (PROTOCOL §5).
public struct MacAddresses: Codable, Equatable, Sendable {
    private static let type = "mac_addresses"
    private let t: String
    public let port: Int
    public let addresses: [String]

    private enum CodingKeys: String, CodingKey { case t, port, addresses }

    public init?(port: Int, addresses: [String]) {
        guard (1...65535).contains(port),
              addresses.allSatisfy({ Self.reachableHost($0) != nil }) else { return nil }
        self.t = Self.type
        self.port = port
        self.addresses = addresses
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let type = try fields.decode(String.self, forKey: .t)
        let port = try fields.decode(Int.self, forKey: .port)
        let addresses = try fields.decode([String].self, forKey: .addresses)
        guard type == Self.type, let message = Self(port: port, addresses: addresses) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid Mac addresses"))
        }
        self = message
    }

    public static func reachable(_ candidates: [String]) -> [String] {
        Set(candidates.compactMap(reachableHost)).sorted()
    }

    private static func reachableHost(_ value: String) -> String? {
        guard value.utf8.count <= 45, !value.contains("%") else { return nil }
        let host = NWEndpoint.Host(value)
        if let bytes = ipv4Bytes(host) {
            guard bytes[0] != 0 || bytes.dropFirst().contains(where: { $0 != 0 }),
                  bytes[0] != 127, !(bytes[0] == 169 && bytes[1] == 254),
                  !(224...239).contains(bytes[0]) else { return nil }
            return bytes.map(String.init).joined(separator: ".")
        }
        guard case .ipv6(let address) = host, !address.isLoopback, !address.isLinkLocal,
              !address.isMulticast, address.rawValue.contains(where: { $0 != 0 }) else { return nil }
        return String(describing: address)
    }

    /// Private address ranges accepted by the listener, including Tailscale's shared IPv4 space.
    public static func isPrivate(_ host: NWEndpoint.Host) -> Bool {
        if let bytes = ipv4Bytes(host) {
            return bytes[0] == 10 || bytes[0] == 127
                || (bytes[0] == 100 && (64...127).contains(bytes[1]))
                || (bytes[0] == 172 && (16...31).contains(bytes[1]))
                || (bytes[0] == 192 && bytes[1] == 168)
                || (bytes[0] == 169 && bytes[1] == 254)
        }
        guard case .ipv6(let address) = host else { return false }
        return address.isLoopback || address.isLinkLocal || ((address.rawValue.first ?? 0) & 0xFE) == 0xFC
    }

    public static func isLoopback(_ host: NWEndpoint.Host) -> Bool {
        if let bytes = ipv4Bytes(host) { return bytes[0] == 127 }
        guard case .ipv6(let address) = host else { return false }
        return address.isLoopback
    }

    /// IPv4 can arrive as an IPv4-mapped address on the dual-stack listener.
    public static func ipv4Bytes(_ host: NWEndpoint.Host) -> [UInt8]? {
        switch host {
        case .ipv4(let address):
            return Array(address.rawValue)
        case .ipv6(let address):
            let bytes = Array(address.rawValue)
            guard bytes.prefix(10).allSatisfy({ $0 == 0 }), bytes[10] == 0xFF, bytes[11] == 0xFF else { return nil }
            return Array(bytes.suffix(4))
        default:
            return nil
        }
    }

    public var endpoints: [String] {
        addresses.map { $0.contains(":") ? "[\($0)]:\(port)" : "\($0):\(port)" }
    }
}
