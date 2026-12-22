// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.Crypto
import dev.andromac.core.Protocol
import dev.andromac.core.Session
import org.json.JSONObject
import java.util.Base64
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

class FileChunkTest {
    @Test fun chunkMatchesTheWireFormatAfterBufferReuse() {
        val id = "a\"\\😀\n"
        for (length in listOf(0, 1, 2, 3, 107, Protocol.FILE_CHUNK - 1, Protocol.FILE_CHUNK)) {
            val buffer = ByteArray(Protocol.FILE_CHUNK) { it.toByte() }
            val expected = Base64.getEncoder().encodeToString(buffer.copyOf(length))
            val frame = Protocol.fileChunk(id, 42, buffer, length)
            buffer.fill(0)
            assertTrue(frame.size + Crypto.TAG_LEN <= Session.MAX_FRAME)
            val msg = JSONObject(frame.decodeToString())
            assertEquals(4, msg.length())
            assertEquals("file_chunk", msg.getString("t"))
            assertEquals(id, msg.getString("id"))
            assertEquals(42, msg.getInt("seq"))
            assertEquals(expected, msg.getString("data"))
        }
    }

    @Test fun slashHeavyChunkStaysWithinFrameLimit() {
        // Android's JSONObject escapes every slash, which can double a Base64 payload.
        val buffer = ByteArray(Protocol.FILE_CHUNK) { -1 }
        val frame = Protocol.fileChunk("f".repeat(32), 0, buffer, buffer.size)
        assertTrue(frame.size + Crypto.TAG_LEN <= Session.MAX_FRAME)
        val encoded = JSONObject(frame.decodeToString()).getString("data")
        assertTrue(Base64.getDecoder().decode(encoded).contentEquals(buffer))
    }

    @Test fun invalidChunkSizesAreRejected() {
        val buffer = ByteArray(Protocol.FILE_CHUNK + 1)
        assertFailsWith<IllegalArgumentException> { Protocol.fileChunk("id", 0, buffer, buffer.size) }
        assertFailsWith<IllegalArgumentException> { Protocol.fileChunk("id", 0, byteArrayOf(), 1) }
        assertFailsWith<IllegalArgumentException> { Protocol.fileChunk("id", 0, buffer, -1) }
    }
}
