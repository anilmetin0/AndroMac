// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.NotificationImage
import dev.andromac.core.Protocol
import org.json.JSONObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertContentEquals
import kotlin.test.assertTrue

class NotificationImageTest {

    @Test
    fun fitShrinksTheLongEdgeAndNeverEnlarges() {
        assertEquals(512 to 384, NotificationImage.fit(4000, 3000, 512))
        assertEquals(96 to 128, NotificationImage.fit(300, 400, 128))
        assertEquals(100 to 50, NotificationImage.fit(100, 50, 512))
        assertEquals(512 to 1, NotificationImage.fit(10000, 1, 512))
        assertEquals(1 to 1, NotificationImage.fit(0, -3, 512))
    }

    @Test
    fun encodePrefersSmallPngForAlphaThenJpegWithOneRetry() {
        val small = ByteArray(1000)
        val big = ByteArray(NotificationImage.MAX_BYTES + 1)
        val qualities = mutableListOf<Int>()

        assertContentEquals(small, NotificationImage.encode(true, png = { it.write(small) }, jpeg = { _, _ -> error("no jpeg") }))

        val jpeg = ByteArray(5000)
        assertContentEquals(jpeg, NotificationImage.encode(true, png = { it.write(big) }) { quality, out ->
            qualities += quality
            out.write(jpeg)
        })
        assertEquals(listOf(95), qualities)

        qualities.clear()
        val retried = NotificationImage.encode(false, png = { error("no png") }) { quality, out ->
            qualities += quality
            out.write(if (quality > 65) big else jpeg)
        }
        assertContentEquals(jpeg, retried)
        assertEquals(listOf(95, 90, 80, 65), qualities)

        assertNull(NotificationImage.encode(false, png = { error("no png") }) { _, out -> out.write(big) })

        // A Mac before 2.0 takes less.
        val medium = ByteArray(NotificationImage.OLD_MAX_BYTES + 1)
        assertNull(NotificationImage.encode(false, NotificationImage.OLD_MAX_BYTES, { error("no png") }) { _, out -> out.write(medium) })
    }

    @Test
    fun onlyAChangedPictureCountsAsNew() {
        val a = NotificationImage.fingerprint("picture", 2, byteArrayOf(1, 2, 3, 4))
        assertEquals("e17828c736f83b5d9ae9d022a1556076ca6c54d9feaa28d2fd2a36adc8583dc4", a)
        assertEquals(a, NotificationImage.fingerprint("picture", 2, byteArrayOf(1, 2, 3, 4)))
        assertNotEquals(a, NotificationImage.fingerprint("picture", 2, byteArrayOf(1, 2, 3, 5)))
        assertNotEquals(a, NotificationImage.fingerprint("avatar", 2, byteArrayOf(1, 2, 3, 4)))
        assertNotEquals(a, NotificationImage.fingerprint("picture", 1, byteArrayOf(1, 2, 3, 4)))

        val sent = NotificationImage.Sent()
        assertTrue(sent.isNew("k", a))
        assertFalse(sent.isNew("k", a))            // re-post or text-only update: no picture
        assertTrue(sent.isNew("other", a))          // per notification key
        assertTrue(sent.isNew("k", "b"))
        sent.forget("k")
        assertTrue(sent.isNew("k", "b"))            // removed on the phone, posted again
    }

    @Test
    fun anotherMacHasNoneOfThePictures() {
        val sent = NotificationImage.Sent()
        assertTrue(sent.changedMac(byteArrayOf(1)))
        assertTrue(sent.isNew("k", "a"))
        assertFalse(sent.changedMac(byteArrayOf(1)))    // a reconnect does not send them all again
        assertFalse(sent.isNew("k", "a"))
        assertTrue(sent.changedMac(byteArrayOf(2)))
        assertTrue(sent.isNew("k", "a"))
    }

    @Test
    fun notificationIncludesPhoneUseAndIdentifiesCalls() {
        for (active in listOf(false, true)) {
            val packet = Protocol.notification(
                "id", "App", "pkg", "", "", silent = false, redacted = true,
                actions = emptyList(), phoneInUse = active, call = true,
            )
            val json = JSONObject(packet.json().decodeToString())
            assertEquals(active, json.getBoolean("phoneInUse"))
            assertTrue(json.getBoolean("call"))
        }
        assertFalse(message(null).has("call"))
    }

    private fun message(image: Protocol.Image?, redacted: Boolean = false) = Protocol.notification(
        id = "k", app = "App", pkg = "p", title = "t", text = "x",
        silent = false, redacted = redacted, actions = emptyList(), image = image,
    ).json().let { JSONObject(it.decodeToString()) }

    @Test
    fun theMessageCarriesOnlyAValidUnredactedPicture() {
        val ok = message(Protocol.Image(ByteArray(3), NotificationImage.AVATAR))
        assertEquals("AAAA", ok.getString("img"))
        assertEquals("avatar", ok.getString("img_kind"))

        assertFalse(message(null).has("img"))
        assertFalse(message(Protocol.Image(ByteArray(3), "picture"), redacted = true).has("img"))
        assertFalse(message(Protocol.Image(ByteArray(3), "sticker")).has("img"))
        assertFalse(message(Protocol.Image(ByteArray(0), "picture")).has("img"))
        val tooBig = ByteArray(NotificationImage.MAX_BYTES + 1)
        assertFalse(message(Protocol.Image(tooBig, "picture")).has("img_kind"))
        val max = message(Protocol.Image(ByteArray(NotificationImage.MAX_BYTES), "picture"))
        assertEquals(NotificationImage.MAX_BASE64, max.getString("img").length)
    }

    @Test
    fun notificationKeepsQuotedMetadataAndBase64Padding() {
        val title = "İçerik \"}\\\n😀"
        for (size in listOf(1, 2, 3, 4097, NotificationImage.MAX_BYTES)) {
            val bytes = ByteArray(size) { (255 - it).toByte() }
            val packet = Protocol.notification(
                id = "k", app = "App", pkg = "p", title = title, text = title,
                silent = true, redacted = false, actions = listOf(Protocol.Action(title, true)),
                image = Protocol.Image(bytes, "picture"),
            )
            val json = JSONObject(packet.json().decodeToString())
            assertEquals(title, json.getString("text"))
            assertEquals(title, json.getJSONArray("actions").getJSONObject(0).getString("title"))
            assertEquals(java.util.Base64.getEncoder().encodeToString(bytes), json.getString("img"))
            assertTrue(packet.json().contentEquals(packet.json()))
        }
    }

    @Test fun appIconPreservesThePackageAndPngBytes() {
        val pkg = "demo.\"\\\n😀"
        for (size in listOf(1, 2, 3, 4096, 65537)) {
            val png = ByteArray(size) { (255 - it).toByte() }
            val expected = java.util.Base64.getEncoder().encodeToString(png)
            val msg = JSONObject(Protocol.appIcon(pkg, png).decodeToString())
            assertEquals(3, msg.length())
            assertEquals("app_icon", msg.getString("t"))
            assertEquals(pkg, msg.getString("pkg"))
            assertEquals(expected, msg.getString("png"))
        }
    }
}
