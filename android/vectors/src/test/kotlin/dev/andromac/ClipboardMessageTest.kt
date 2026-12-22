// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.Protocol
import org.json.JSONObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class ClipboardMessageTest {
    @Test fun clipboardPreservesTextMarkerAndTimestampOnRetry() {
        val controls = (0..31).map { it.toChar() }.joinToString("")
        val examples = listOf("", "İstanbul 🙂 / </script>", controls, "\"},\"sensitive\":true,\\",
            "İ".repeat(65_537), "🙂".repeat(32_768), "a".repeat(65_535) + "🙂")
        for (text in examples) for (sensitive in listOf(false, true)) {
            val clip = Protocol.Clipboard(text, sensitive)
            val first = clip.json()
            assertTrue(first.contentEquals(clip.json()))
            val msg = JSONObject(first.decodeToString())
            assertEquals("clipboard", msg.getString("t"))
            assertEquals(sensitive, msg.has("sensitive"))
            if (sensitive) assertTrue(msg.getBoolean("sensitive"))
            assertTrue(msg.getLong("ts") > 0)
            val previous = JSONObject().put("text", text.take(Protocol.MAX_CLIPBOARD))
            val expected = JSONObject(previous.toString().toByteArray().decodeToString())
            assertEquals(expected.getString("text"), msg.getString("text"))
        }
    }
}
