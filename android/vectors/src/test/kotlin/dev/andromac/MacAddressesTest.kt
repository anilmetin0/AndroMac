// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.NetworkInfo
import dev.andromac.core.Protocol
import org.json.JSONObject
import java.net.InetAddress
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class MacAddressesTest {
    @Test fun ipv4RequiresFourCanonicalDecimalOctets() {
        for (i in 0..255) {
            val host = "10.$i.0.255"
            assertEquals(host, NetworkInfo.reachableAddress(host)?.second?.hostAddress)
        }
        for (bad in listOf("", "00", "01", "000", "256", "1000", "+1", "-1", " 1", "１", "a", "1.2")) {
            for (index in 0..3) {
                val parts = mutableListOf("192", "168", "10", "20")
                parts[index] = bad
                val host = parts.joinToString(".")
                assertNull(NetworkInfo.reachableAddress(host), host)
            }
        }
    }

    @Test fun wireFormat() {
        val json = """{"t":"mac_addresses","port":47390,"addresses":["192.168.1.5","100.64.0.5","fd7a:115c:a1e0::5"]}"""
        val message = Protocol.MacAddresses(47390, listOf("192.168.1.5", "100.64.0.5", "fd7a:115c:a1e0::5"))
        assertEquals(message, Protocol.readMacAddresses(JSONObject(json)))
        assertEquals(message, Protocol.readMacAddresses(message.json()))
        assertNull(Protocol.readMacAddresses(JSONObject(json.replace("47390", "65536"))))
        assertNull(Protocol.readMacAddresses(JSONObject(json.replace("47390", "\"47390\""))))
        assertNull(Protocol.readMacAddresses(JSONObject(json.replace("192.168.1.5", "mac.example.com"))))
        val empty = Protocol.MacAddresses(47390, emptyList())
        assertEquals(empty, Protocol.readMacAddresses(empty.json()))
    }

    @Test fun filtersUnusableAddressesWithoutResolvingNames() {
        val hosts = listOf("::", "::1", "0.0.0.0", "127.0.0.1", "169.254.3.4", "fe80::1",
            "224.0.0.1", "ff02::1", "mac.local", "127.1", "100.64.0.5", "fd7a:115c:a1e0::5",
            "100.64.0.5", "2001:db8::1")
        assertEquals(listOf("100.64.0.5", "fd7a:115c:a1e0::5", "2001:db8::1"),
            hosts.mapNotNull(NetworkInfo::reachableAddress).distinct().map { it.first })
    }

    @Test fun manualAndLastSuccessComeFirstWithoutDuplicates() {
        val saved = Protocol.MacAddresses(47390, listOf("192.168.1.5", "100.64.0.5", "fd7a:115c:a1e0::5"))
        val withHistory = NetworkInfo.dialOrder("mac.tailnet.ts.net", "100.64.0.5:47390", saved)
        assertEquals(listOf("mac.tailnet.ts.net:47390", "100.64.0.5:47390", "192.168.1.5:47390",
            "[fd7a:115c:a1e0::5]:47390"), withHistory.map { it.toString() })
        assertEquals(listOf("[fd7a:115c:a1e0::5]:47390", "192.168.1.5:47390", "100.64.0.5:47390"),
            NetworkInfo.dialOrder("[fd7a:115c:a1e0::5]:47390", "fd7a:115c:a1e0:0:0:0:0:5:47390", saved)
                .map { it.toString() })
        // Where the Mac just called from, and IPv4 before the IPv6 the last link went over.
        assertEquals(listOf("192.168.1.9:47390", "192.168.1.5:47390", "100.64.0.5:47390", "[fd7a:115c:a1e0::5]:47390"),
            NetworkInfo.dialOrder(null, "[fd7a:115c:a1e0::5]:47390", saved, knocked = "192.168.1.9").map { it.toString() })
        assertEquals("mac.local:12345",
            NetworkInfo.dialOrder("mac.local", "192.168.1.5:12345", null, includeLast = false)
                .single().toString())
        assertEquals("[fe80::1%5]:47390", NetworkInfo.parseLastEndpoint("fe80::1%5:47390")?.toString())
        assertNull(NetworkInfo.parseEndpoint("bad/path:42"))
        assertNull(NetworkInfo.parseEndpoint("mac.local:0"))
        assertNull(NetworkInfo.parseEndpoint("[100.64.0.5]:42"))
        assertEquals("mac.local.:42", NetworkInfo.parseEndpoint(" mac.local.:42 ")?.toString())
    }

    @Test fun knockSourceMatchesPrivateOverlayRanges() {
        for (ip in listOf("10.1.2.3", "172.16.0.1", "192.168.1.2", "100.64.0.0", "100.127.255.255",
            "fc00::1", "fd7a:115c:a1e0::5", "fec0::1")) {
            assertTrue(NetworkInfo.isKnockSource(InetAddress.getByName(ip)), ip)
        }
        for (ip in listOf("100.63.255.255", "100.128.0.0", "8.8.8.8", "127.0.0.1", "fe80::1", "2001:db8::1")) {
            assertFalse(NetworkInfo.isKnockSource(InetAddress.getByName(ip)), ip)
        }
    }

    @Test fun remoteTakesOnlyAWholeKeyAndAnHttpsRelay() {
        fun read(id: String?, relay: String? = null) =
            Protocol.readRemote(JSONObject().put("t", "remote").put("id", id).put("relay", relay))
        val id = "0123456789abcdef".repeat(4)
        assertEquals(Protocol.Remote(id, "https://relay.example/"), read(id, "https://relay.example/"))
        assertEquals(Protocol.Remote(id, null), read(id, "http://relay.example/"))
        assertEquals(Protocol.Remote(id, null), read(id, "https://" + "a".repeat(255)))
        assertEquals(Protocol.Remote(null, null), read(null))       // switched off on the Mac
        for (bad in listOf(id.drop(1), id + "0", id.uppercase(), "g".repeat(64))) assertNull(read(bad), bad)
        assertNull(Protocol.readRemote(JSONObject().put("t", "hello").put("id", id)))
    }
}
