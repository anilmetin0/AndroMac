// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import java.net.InetAddress

/** The addresses the Mac is dialled at: what is accepted, how it is written down, which goes first. */
object NetworkInfo {

    private val ipv6 = Regex("[0-9a-fA-F:.]{2,45}")
    private val hostnameLabel = Regex("[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?")

    // Validate the literal before calling InetAddress, which would otherwise also resolve names.
    private fun numericAddress(host: String): InetAddress? = when {
        ':' in host && ipv6.matches(host.substringBefore('%')) &&
            host.substringAfter('%', "0").all { it.isLetterOrDigit() || it in "_.-" } ->
            runCatching { InetAddress.getByName(host) }.getOrNull()
        else -> ipv4Address(host)
    }

    // Parse exactly four decimal octets without allocating substrings or accepting leading zeroes.
    private fun ipv4Address(host: String): InetAddress? {
        if (host.length !in 7..15) return null
        val bytes = ByteArray(4)
        var start = 0
        for (i in bytes.indices) {
            val end = if (i == 3) host.length else host.indexOf('.', start)
            if (end - start !in 1..3 || end - start > 1 && host[start] == '0') return null
            var value = 0
            for (j in start until end) {
                val digit = host[j] - '0'
                if (digit !in 0..9) return null
                value = value * 10 + digit
            }
            if (value > 255) return null
            bytes[i] = value.toByte()
            start = end + 1
        }
        return InetAddress.getByAddress(bytes)
    }

    fun reachableAddress(host: String): Pair<String, InetAddress>? =
        numericAddress(host)?.takeUnless {
            '%' in host || it.isAnyLocalAddress || it.isLoopbackAddress || it.isLinkLocalAddress || it.isMulticastAddress
        }?.let { host to it }

    fun isKnockSource(address: InetAddress): Boolean =
        address.isSiteLocalAddress || isOverlayAddress(address)

    fun isOverlayAddress(address: InetAddress): Boolean {
        val bytes = address.address
        return if (bytes.size == 4) bytes[0].toInt() == 100 && bytes[1].toInt() and 0xc0 == 0x40
        else bytes[0].toInt() and 0xfe == 0xfc
    }

    data class Endpoint(val host: String, val port: Int?) {
        internal fun identity() = (numericAddress(host)?.hostAddress ?: host.lowercase()) to port

        override fun toString(): String = when {
            port == null -> host
            ':' in host -> "[$host]:$port"
            else -> "$host:$port"
        }
    }

    /** Brackets disambiguate an IPv6 literal followed by a port. A bare IPv6 literal uses the known port. */
    fun parseEndpoint(input: String, defaultPort: Int? = null): Endpoint? {
        val value = input.trim()
        if (value.length !in 1..260) return null
        val bracketed = value.startsWith('[')
        val (host, suffix) = when {
            bracketed -> {
                val end = value.indexOf(']')
                if (end < 0) return null
                value.substring(1, end) to value.substring(end + 1)
            }
            value.count { it == ':' } == 1 -> value.substringBefore(':') to value.substring(value.indexOf(':'))
            else -> value to ""
        }
        val numeric = numericAddress(host)
        if (':' in host || bracketed) {
            if (':' !in host || numeric == null) return null
        } else if (numeric == null) {
            val name = host.removeSuffix(".")
            if (name.length !in 1..253 || name.all { it.isDigit() || it == '.' } ||
                name.split('.').any { !hostnameLabel.matches(it) }) return null
        }
        val port = if (suffix.isEmpty()) defaultPort else {
            if (!suffix.startsWith(':') || suffix.length !in 2..6 || suffix.drop(1).any { it !in '0'..'9' }) return null
            suffix.drop(1).toInt().takeIf { it in 1..65535 } ?: return null
        }
        return Endpoint(host, port)
    }

    // Older versions wrote unbracketed IPv6 followed by the port. Read that format too.
    fun parseLastEndpoint(value: String): Endpoint? =
        if (value.count { it == ':' } > 1 && !value.startsWith('[')) {
            parseEndpoint("[${value.substringBeforeLast(':')}]:${value.substringAfterLast(':')}")
        } else parseEndpoint(value)

    /**
     * [knocked] is where the Mac has just called from. IPv4 goes before IPv6: a Mac that changes networks
     * has it again seconds sooner, and one link over IPv6 kept every later one there.
     */
    fun dialOrder(
        manual: String?, last: String?, saved: Protocol.MacAddresses?, includeLast: Boolean = true, knocked: String? = null,
    ): List<Endpoint> {
        val lastEndpoint = last?.let(::parseLastEndpoint)
        val port = saved?.port ?: lastEndpoint?.port
        val known = buildList {
            if (includeLast) lastEndpoint?.let(::add)
            saved?.addresses?.forEach { add(Endpoint(it, saved.port)) }
        }
        return buildList {
            knocked?.let { add(Endpoint(it, port)) }
            manual?.let { parseEndpoint(it, port) }?.let(::add)
            addAll(known.sortedBy { ':' in it.host })
        }.filter { it.port != null }.distinctBy(Endpoint::identity)
    }

    /**
     * The network part of an address: `192.168.1.42` with prefix 24 is `192.168.1.0/24`. Part of
     * the key `LinkService` uses to recognise the network the Mac was last reached on.
     */
    fun networkPrefix(address: ByteArray, prefixLength: Int): String {
        val masked = address.mapIndexed { i, b ->
            val bits = (prefixLength - i * 8).coerceIn(0, 8)
            (b.toInt() and (0xFF shl (8 - bits))).toByte()
        }.toByteArray()
        return "${java.net.InetAddress.getByAddress(masked).hostAddress}/$prefixLength"
    }

    /** "192.168.1.42" -> "192.168.1" — used to compare whether two devices sit on the same subnet. */
    fun subnetOf(ip: String?): String? =
        ip?.substringBeforeLast('.', missingDelimiterValue = "")?.takeIf { it.isNotEmpty() }
}
