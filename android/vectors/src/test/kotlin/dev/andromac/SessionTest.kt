// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.Crypto
import dev.andromac.core.Protocol
import dev.andromac.core.Session
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.net.Socket
import kotlin.test.Test
import kotlin.test.assertEquals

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
}
