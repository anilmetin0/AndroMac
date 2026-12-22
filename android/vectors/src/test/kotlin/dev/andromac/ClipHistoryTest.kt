// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.feature.ClipHistory
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull

class ClipHistoryTest {

    @Test
    fun previewAndRowIdsFollowReplacementAndClear() {
        ClipHistory.clear()
        assertNull(ClipHistory.latestPreview())
        for (text in listOf("", "\n", "a\rb", "b\nc", "c\r\nd", "İ".repeat(65536))) {
            ClipHistory.add(text, fromMac = true)
            repeat(2) { assertEquals(text.lineSequence().first(), ClipHistory.latestPreview()) }
        }
        val old = ClipHistory.list()
        ClipHistory.add("b\nc", fromMac = false)
        val current = ClipHistory.list()
        assertEquals("b", ClipHistory.latestPreview())
        assertEquals(old.filter { it.text != "b\nc" }, current.drop(1))
        assertFalse(old.any { it.id == current.first().id })
        assertEquals(current.size, current.map { it.id }.distinct().size)
        ClipHistory.clear()
        assertNull(ClipHistory.latestPreview())
    }

    @Test
    fun removingAnEntryLeavesTheRestAndMovesThePreview() {
        ClipHistory.clear()
        for (text in listOf("old", "middle", "new")) ClipHistory.add(text, fromMac = true)
        val (new, middle) = ClipHistory.list()
        ClipHistory.remove(middle.id)
        assertEquals(listOf("new", "old"), ClipHistory.list().map { it.text })
        ClipHistory.remove(new.id)
        assertEquals("old", ClipHistory.latestPreview())
        ClipHistory.remove(ClipHistory.list().single().id)
        assertNull(ClipHistory.latestPreview())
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
