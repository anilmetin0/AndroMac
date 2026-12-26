// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import java.net.InetAddress

/**
 * Which discovered Mac to dial, and what a pin mismatch means. Pure Kotlin, unit-tested in
 * :vectors. The Bonjour record carries no key (PROTOCOL §1), so the advertised name is the only
 * hint before the handshake proves who answered.
 */
object MacPick {

    /** [service] is the Bonjour instance name (unique on the LAN), [name] the Mac's own `n`, [shape] only for its picture. */
    data class Peer(val host: InetAddress, val port: Int, val service: String, val name: String, val shape: Protocol.MacShape = Protocol.MacShape.NOTCH) {
        /** How a Mac that is not ours is remembered for the rest of this network session. */
        val id: String get() = "$service@${host.hostAddress}"
    }

    /**
     * Pairing with [target]: that service only. Paired: Macs already proven not ours are
     * dropped, and the one advertising the saved name goes first.
     */
    fun dialOrder(peers: List<Peer>, pairedName: String, notOurs: Set<String>, target: String?): List<Peer> =
        if (target != null) peers.filter { it.service == target }
        else peers.filter { it.id !in notOurs }.sortedBy { it.name != pairedName }

    /** A saved Mac as [follow] sees it: [network] is the LAN it was last reached on. */
    data class Saved(val key: String, val network: String?, val lastSeen: Long)

    /**
     * The saved Mac to dial instead of the [active] one, because the phone was carried from that
     * one's network to theirs ([here]); null to stay. On one network with both, the active one stays.
     */
    fun follow(saved: List<Saved>, active: String?, here: String?): Saved? {
        val home = saved.firstOrNull { it.key == active }?.network
        if (here == null || home == null || home == here) return null
        return saved.filter { it.key != active && it.network == here }.maxByOrNull { it.lastSeen }
    }

    /**
     * A pinned key that does not match is a key change only when the Mac claims our Mac's name
     * (or no name was saved). Any other Mac is simply somebody else's, and is skipped quietly.
     */
    fun isKeyChange(advertisedName: String, pairedName: String): Boolean =
        pairedName.isEmpty() || advertisedName == pairedName

    /**
     * After a pin mismatch with [dialed]: true to mark it not ours and dial the next. A Mac with
     * our Mac's name is a key change only once no other Mac of that name is [left] to try: a
     * neighbour may have named theirs the same.
     */
    fun skipOnMismatch(dialed: Peer, pairedName: String, left: Collection<Peer>): Boolean =
        !isKeyChange(dialed.name, pairedName) || left.any { it.name == pairedName }
}
