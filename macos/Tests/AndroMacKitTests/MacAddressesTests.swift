// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import Foundation
import Network
import Testing
@testable import AndroMacKit

struct MacAddressesTests {
    @Test func wireFormat() throws {
        let json = Data(#"{"t":"mac_addresses","port":47390,"addresses":["192.168.1.5","100.64.0.5","fd7a:115c:a1e0::5"]}"#.utf8)
        let decoder = JSONDecoder()
        let message = try #require(MacAddresses(port: 47390, addresses: ["192.168.1.5", "100.64.0.5", "fd7a:115c:a1e0::5"]))
        #expect(try decoder.decode(MacAddresses.self, from: json) == message)
        let encoded = try JSONEncoder().encode(message)
        #expect(try decoder.decode(MacAddresses.self, from: encoded) == message)
        #expect(throws: DecodingError.self) {
            try decoder.decode(MacAddresses.self, from: Data(#"{"t":"mac_addresses","port":0,"addresses":[]}"#.utf8))
        }
        #expect(throws: DecodingError.self) {
            try decoder.decode(MacAddresses.self, from: Data(#"{"t":"mac_addresses","port":47390,"addresses":["mac.local"]}"#.utf8))
        }
        #expect(MacAddresses(port: 47390, addresses: []) != nil)
    }

    @Test func usableAddressesAreStableAndSorted() {
        let inputs = ["::", "::1", "0.0.0.0", "127.0.0.1", "169.254.3.4", "fe80::1",
                      "224.0.0.1", "ff02::1", "mac.local", "127.1", "100.64.0.5", "fd7a:115c:a1e0::5",
                      "100.64.0.5", "2001:db8::1"]
        #expect(MacAddresses.reachable(inputs) == ["100.64.0.5", "2001:db8::1", "fd7a:115c:a1e0::5"])
    }

    @Test func sharedIPv4RangeIsAcceptedIncludingMappedIPv6() {
        for host in ["192.168.1.5", "100.64.0.0", "100.127.255.255", "::ffff:100.64.0.5", "fd7a:115c:a1e0::5"] {
            #expect(MacAddresses.isPrivate(NWEndpoint.Host(host)), "Expected to accept \(host)")
        }
        for host in ["100.63.255.255", "100.128.0.0", "8.8.8.8", "2001:db8::1", "mac.local"] {
            #expect(!MacAddresses.isPrivate(NWEndpoint.Host(host)), "Expected to reject \(host)")
        }
    }

    @Test func loopbackIsOnlyThisMac() {
        for ip in ["127.0.0.1", "::1", "::ffff:127.0.0.1"] { #expect(MacAddresses.isLoopback(NWEndpoint.Host(ip))) }
        for ip in ["192.168.1.5", "10.0.0.1", "fe80::1", "example.com"] { #expect(!MacAddresses.isLoopback(NWEndpoint.Host(ip))) }
    }
}
