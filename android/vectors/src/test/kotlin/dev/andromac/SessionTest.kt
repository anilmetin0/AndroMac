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
