// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.vectors

import dev.andromac.core.Crypto
import dev.andromac.core.Protocol
import dev.andromac.core.Session
import dev.andromac.core.UntrustedPeerException
import org.json.JSONObject
import java.net.InetSocketAddress
import java.net.Socket

/**
 * The client (role A) that runs the real `Session.connect` code on a plain JVM.
 * It connects to the `andromac-selftest handshake <port>` responder.
 *
 * Three rounds:
 *  1. No pin -> we expect an UntrustedPeerException; the SAS must be THE SAME on both sides.
 *  2. A different key pinned -> the phone must stop before sending its static key (no SAS).
 *  3. The learned key pinned -> the session must come up, hello must arrive, and a message
 *     must go out.
 *
 * Three more with ML-KEM, for the secret the Mac's hello carried:
 *  4. With it -> the session must come up, and the Mac knows from then on that this phone has it.
 *  5. Without it -> the right key alone must no longer do: the Mac asks to pair again.
 *  6. With a wrong one -> the Mac must hang up.
 */
fun runHandshakeClient(host: String, port: Int, suite: Crypto.Suite) {
    val priv = privateFromScalar(ByteArray(32) { 0x11 })
    val pub = unhex(PUB1_HEX)

    // Round 1 — unpaired
    var learned: ByteArray? = null
    connect(host, port) { socket ->
        try {
            Session.connect(socket, priv, pub, "SelfTestMac", suite, pinnedKeyFor = { null })
            println("round1=UNEXPECTED_SUCCESS")
        } catch (e: UntrustedPeerException) {
            println("round1=untrusted sas=${e.sas} mismatch=${e.pinMismatch}")
            println("round1_peerkey=${hex(e.peerStaticPub)}")
            learned = e.peerStaticPub
        }
    }

    val pinned = learned
    if (pinned == null) {
        println("round2=skipped (round 1 did not learn a key)")
        return
    }

    // Round 2 — a DIFFERENT key pinned: the attempt must stop before our static key goes out
    // (no SAS), and the responder must see message 3 never arrive.
    val wrong = pinned.copyOf().also { it[it.lastIndex] = (it[it.lastIndex].toInt() xor 1).toByte() }
    connect(host, port) { socket ->
        try {
            Session.connect(socket, priv, pub, "SelfTestMac", suite, pinnedKeyFor = { wrong })
            println("round2=UNEXPECTED_SUCCESS")
        } catch (e: UntrustedPeerException) {
            println("round2=untrusted sas=${e.sas} mismatch=${e.pinMismatch}")
        }
    }

    // Round 3 — pinned
    var secret: ByteArray? = null
    fun pinnedRound(round: Int, known: ByteArray?) = connect(host, port) { socket ->
        Session.connect(socket, priv, pub, "SelfTestMac", suite, secretFor = { known }, pinnedKeyFor = { pinned }).use { session ->
            println("round$round=connected sas=${session.sas}")
            val hello = session.receive()
            secret = Protocol.readSecret(hello)
            println("round${round}_hello=${hello.optString("t")} name=${hello.optString("name")}")

            // Counter progression: MESSAGE_COUNT frames in each direction. A single message
            // never pushes the nonce past 1; a counter bug shows up on the Nth message, not
            // on the first.
            val received = ArrayList<Int>(MESSAGE_COUNT)
            for (i in 1..MESSAGE_COUNT) {
                received += session.receive().optInt("seq", -1)
            }
            println("round${round}_seq=${received.joinToString(",")}")
            for (i in 1..MESSAGE_COUNT) {
                session.send(JSONObject().put("t", "pong").put("seq", i))
            }

            session.sendJson(Protocol.Clipboard("merhaba mac").json())
            println("round${round}_sent=clipboard")
            Thread.sleep(300)      // give the responder time to read
        }
    }
    pinnedRound(3, null)
    if (suite != Crypto.Suite.HYBRID) return
    pinnedRound(4, secret)
    for ((round, known) in listOf(5 to null, 6 to ByteArray(32))) {
        println("round$round=" + runCatching { pinnedRound(round, known) }.fold({ "UNEXPECTED_SUCCESS" }, { "refused" }))
    }
}

/** Must be THE SAME as `messageCount` on the Swift side. */
private const val MESSAGE_COUNT = 12

private fun connect(host: String, port: Int, body: (Socket) -> Unit) {
    Socket().use { socket ->
        socket.tcpNoDelay = true
        socket.connect(InetSocketAddress(host, port), 5_000)
        socket.soTimeout = 10_000
        body(socket)
    }
}
