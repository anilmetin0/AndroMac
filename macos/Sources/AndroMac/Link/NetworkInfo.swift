// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Foundation
import SystemConfiguration

/// This Mac's local network address.
///
/// Shown in the pairing steps and in Settings: the most common reason for not connecting is that
/// the phone and the Mac are on DIFFERENT networks, and the phone shows its own address. Reading the Wi-Fi name requires location permission on macOS; reading the IP does not.
enum NetworkInfo {

    static func reachableAddresses() -> [String] {
        MacAddresses.reachable(interfaceAddresses(ipv4OnLANOnly: false))
    }

    /// Observe address changes even when the default path is unchanged (e.g. a split-tunnel VPN).
    static func watchAddresses(on queue: DispatchQueue) -> SCDynamicStore? {
        guard let store = SCDynamicStoreCreate(nil, "AndroMac" as CFString, { _, keys, _ in
            let moved = (keys as? [String] ?? []).contains {
                $0.hasPrefix("State:/Network/Global/") || $0.hasPrefix("State:/Network/Interface/en") && $0.hasSuffix("/Link")
            }
            Task { await Server.shared.refreshAddresses(moved: moved) }
        }, nil) else { return nil }
        let patterns = ["State:/Network/(Interface|Service|Global)/[^/]+/(IPv4|IPv6|Link)",
                        "State:/Network/Global/(IPv4|IPv6)"]
        guard SCDynamicStoreSetNotificationKeys(store, nil, patterns as CFArray),
              SCDynamicStoreSetDispatchQueue(store, queue) else { return nil }
        return store
    }

    /// E.g. "192.168.1.5", or nil if there is no local network.
    static func localIPv4() -> String? {
        interfaceAddresses(ipv4OnLANOnly: true).first { !$0.hasPrefix("169.254.") }
    }

    /// This Mac's address inside a VPN such as Tailscale, or nil when none is up. By interface, not by
    /// range: a home router may hand out the same private ranges.
    static func vpnAddress() -> String? {
        let addresses = MacAddresses.reachable(interfaceAddresses(ipv4OnLANOnly: false, tunnelsOnly: true))
        return addresses.first { !$0.contains(":") } ?? addresses.first
    }

    private static func interfaceAddresses(ipv4OnLANOnly: Bool, tunnelsOnly: Bool = false) -> [String] {
        var addresses: [String] = []
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }

        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = pointer.pointee
            guard let address = interface.ifa_addr else { continue }
            let family = Int32(address.pointee.sa_family)
            guard family == AF_INET || !ipv4OnLANOnly && family == AF_INET6 else { continue }

            let flags = Int32(interface.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }

            if tunnelsOnly, !["utun", "ipsec", "ppp", "wg"].contains(where: String(cString: interface.ifa_name).hasPrefix) { continue }
            if ipv4OnLANOnly && !String(cString: interface.ifa_name).hasPrefix("en") { continue }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(
                address, socklen_t(address.pointee.sa_len),
                &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST
            )
            guard result == 0 else { continue }
            let candidate = String(decoding: host.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
            addresses.append(candidate)
        }
        return addresses
    }
}
