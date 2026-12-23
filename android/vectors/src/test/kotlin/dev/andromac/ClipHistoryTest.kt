// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.feature.ClipHistory
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse

class ClipHistoryTest {

    @Test
    fun aRepeatedTextIsANewRowAndTheRestKeepTheirs() {
        ClipHistory.clear()
        for (text in listOf("a", "b", "c")) ClipHistory.add(text, fromMac = true)
        val old = ClipHistory.list()
        ClipHistory.add("b", fromMac = false)
        val current = ClipHistory.list()
        assertEquals(old.filter { it.text != "b" }, current.drop(1))
        assertFalse(old.any { it.id == current.first().id })
    }

    @Test
    fun removingAnEntryLeavesTheRest() {
        ClipHistory.clear()
        for (text in listOf("old", "middle", "new")) ClipHistory.add(text, fromMac = true)
        ClipHistory.remove(ClipHistory.list()[1].id)
        assertEquals(listOf("new", "old"), ClipHistory.list().map { it.text })
    }

    @Test
    fun boundedNewestFirstAndDeduplicated() {
        ClipHistory.clear()
        repeat(25) { ClipHistory.add("t$it", fromMac = it % 2 == 0) }
        val list = ClipHistory.list()
        assertEquals(20, list.size)
        assertEquals("t24", list.first().text)
        assertEquals("t5", list.last().text)

        ClipHistory.add("t10", fromMac = true)       // a repeat moves up, it is not stored twice
        assertEquals(listOf("t10", "t24"), ClipHistory.list().take(2).map { it.text })
        assertEquals(20, ClipHistory.list().size)

        ClipHistory.clear()
        assertEquals(0, ClipHistory.list().size)
    }
}
