// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.Conversation
import dev.andromac.core.Conversation.Message
import dev.andromac.core.Protocol
import org.json.JSONObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse

class ConversationTest {
    @Test fun whatWaitsAboveTheNewestMessage() {
        val chat = listOf(Message("Deniz", "Hi"), Message(null, "Hello"), Message("Deniz", "Are you there?"), Message("Deniz", " "), Message("Deniz", "At the door"))
        assertEquals(listOf("Are you there?"), Conversation.earlier(chat, "At the door"))
        assertEquals(emptyList(), Conversation.earlier(chat, "3 new messages"))
        assertEquals(emptyList(), Conversation.earlier(chat.take(2), "Hello"))
        assertEquals(emptyList(), Conversation.earlier(emptyList(), "Hi"))
    }

    @Test fun aGroupNamesTheOthers() {
        val group = listOf(Message("Ege", "Tonight?"), Message("Deniz", "Yes"), Message("Deniz", "At eight"))
        assertEquals(listOf("Ege: Tonight?", "Yes"), Conversation.earlier(group, "At eight"))
        val long = List(30) { Message("Ege", "$it") }
        assertEquals((20..28).map { "$it" }, Conversation.earlier(long, "29"))
    }

    @Test fun nothingOfThemLeavesARedactedNotification() {
        fun sent(redacted: Boolean) = JSONObject(Protocol.notification(
            "id", "Chat", "chat", "Deniz", "B", silent = false, redacted = redacted, actions = emptyList(), earlier = listOf("A"),
        ).json().decodeToString())
        assertEquals("A", sent(false).getJSONArray("earlier").getString(0))
        assertFalse(sent(true).has("earlier"))
    }
}
