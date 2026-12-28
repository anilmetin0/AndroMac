// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

/** The messages of a chat's notification that wait above its newest one (PROTOCOL §5 `earlier`). */
object Conversation {
    /** A [sender] of null is the phone's own user. */
    data class Message(val sender: String?, val text: String)

    const val MAX_EARLIER = 9

    /**
     * Oldest first, back to the user's own last answer: what stands before that was read. Empty when [text],
     * which the notification shows, is not the newest message: the app then says something else with it.
     */
    fun earlier(messages: List<Message>, text: String): List<String> {
        val unread = messages.takeLastWhile { it.sender != null }
        val newest = unread.lastOrNull()?.takeIf { it.text.trim() == text.trim() } ?: return emptyList()
        return unread.dropLast(1).filter { it.text.isNotBlank() }.takeLast(MAX_EARLIER)
            .map { if (it.sender == newest.sender) it.text else "${it.sender}: ${it.text}" }
    }
}
