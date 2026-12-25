// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.Crypto
import dev.andromac.core.OlderPeerException
import dev.andromac.core.Protocol
import dev.andromac.core.Session
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import kotlin.concurrent.thread
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertIs
import kotlin.test.assertIsNot

class SessionTest {
    @Test fun asciiScanChecksEveryLaneAndTailByte() {
        for (size in 0..24) {
            val bytes = ByteArray(size) { 0x7f }
            assertEquals(true, Session.isAscii(bytes))
            for (i in bytes.indices) {
                for (value in 128..255) {
                    bytes[i] = value.toByte()
                    assertEquals(false, Session.isAscii(bytes), "size=$size index=$i value=$value")
                }
                bytes[i] = 0x7f
            }
        }
    }

    @Test fun encryptedFramesPreserveAsciiAndTrailingUnicode() {
        val key = Crypto.randomBytes(32)
        val prefix = "A".repeat(Protocol.FILE_CHUNK)
        val messages = listOf("İstanbul", prefix, prefix + "ş😀", "👋" + prefix, "ok")
        val wire = ByteArrayOutputStream()
        DataOutputStream(wire).use { out ->
            messages.forEachIndexed { index, text ->
                val sealed = Crypto.seal(key, index + 1L, """{"text":"$text"}""".toByteArray())
                out.writeInt(sealed.size)
                out.write(sealed)
            }
        }
        Session(Socket(), DataInputStream(wire.toByteArray().inputStream()), DataOutputStream(ByteArrayOutputStream()),
            Crypto.randomBytes(32), key, byteArrayOf(), "").use { session ->
            messages.forEach { assertEquals(it, session.receive().getString("text")) }
        }
    }

    /** `close` clears the keys, and what is left in the buffer must not be opened with the cleared ones. */
    @Test fun aClosedSessionTakesNothingMore() {
        val key = Crypto.randomBytes(32)
        val wire = ByteArrayOutputStream()
        DataOutputStream(wire).use { out ->
            for ((counter, sealing) in listOf(1L to key, 2L to ByteArray(32))) {
                val sealed = Crypto.seal(sealing, counter, """{"t":"sleep"}""".toByteArray())
                out.writeInt(sealed.size)
                out.write(sealed)
            }
        }
        val session = Session(Socket(), DataInputStream(wire.toByteArray().inputStream()), DataOutputStream(ByteArrayOutputStream()),
            Crypto.randomBytes(32), key, byteArrayOf(), "")
        assertEquals("sleep", session.receive().getString("t"))
        session.close()
        assertFailsWith<IOException> { session.receive() }
    }

    @Test fun aMacThatHangsUpOnTheHybridHandshakeIsAnOlderOne() {
        val mac = Crypto.generateKeyPair()
        fun dial(suite: Crypto.Suite) = ServerSocket(0, 1, InetAddress.getLoopbackAddress()).use { server ->
            val old = thread { server.accept().use { DataInputStream(it.getInputStream()).readFully(ByteArray(66)) } }
            val phone = Socket(server.inetAddress, server.localPort)
            runCatching { Session.connect(phone, mac.private, Crypto.encodePublic(mac.public), "", suite) { null } }
                .exceptionOrNull().also { old.join() }
        }
        assertIs<OlderPeerException>(dial(Crypto.Suite.HYBRID))
        assertIsNot<OlderPeerException>(dial(Crypto.Suite.CLASSIC))
    }
}
