// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.TouchPad
import dev.andromac.core.inParts
import dev.andromac.core.typed
import kotlin.test.Test
import kotlin.test.assertEquals

class TouchPadTest {
    private val log = mutableListOf<String>()
    private val pad = TouchPad(object : TouchPad.Out {
        override fun move(dx: Float, dy: Float) { log += "move" }
        override fun scroll(dx: Float, dy: Float) { log += "scroll" }
        override fun click(right: Boolean) { log += if (right) "right" else "click" }
        override fun hold(down: Boolean) { log += if (down) "hold" else "release" }
    })

    @Test fun aTapClicksAndTwoFingersRightClick() {
        pad.down(0); pad.up(100)
        pad.down(1000); pad.moved(2, 1f, 0f); pad.up(1100)
        assertEquals(listOf("click", "right"), log)
    }

    @Test fun aSlowTouchOrAMoveIsNoClick() {
        pad.down(0); pad.up(600)
        pad.down(1000); pad.moved(1, 20f, 0f); pad.up(1100)
        assertEquals(listOf("move"), log)
    }

    @Test fun tapThenDragHoldsTheButtonAndAlwaysLetsGo() {
        pad.down(0); pad.up(80)
        pad.down(200); pad.moved(1, 20f, 0f); pad.moved(1, 5f, 0f); pad.up(900)
        assertEquals(listOf("click", "hold", "move", "move", "release"), log)
        log.clear()
        pad.down(2000); pad.up(2080); pad.down(2200); pad.moved(1, 20f, 0f); pad.release()
        assertEquals("release", log.last())
    }

    @Test fun theLastFingerOfAScrollDoesNotMoveThePointer() {
        pad.down(0); pad.moved(2, 0f, 20f); pad.moved(1, 0f, 20f); pad.up(300)
        assertEquals(listOf("scroll"), log)
    }

    @Test fun onlyTheChangedTextIsSent() {
        assertEquals(0 to "a", typed("mer", "mera"))
        assertEquals(2 to "haba", typed("mera", "mehaba"))
        assertEquals(1 to "", typed("ok😀", "ok"))
        assertEquals(1 to "", typed("a👍🏽", "a"))
        assertEquals(1 to "", typed("a🇹🇷", "a"))
        assertEquals(1 to "👍🏽", typed("a👍", "a👍🏽"))
        assertEquals(0 to "", typed("a", "a"))
    }

    @Test fun aLongPasteGoesInParts() {
        assertEquals(emptyList<Pair<Int, String>>(), inParts(0 to ""))
        assertEquals(listOf(1 to "ab"), inParts(1 to "ab"))
        assertEquals(listOf(3 to "", 2 to "abc", 0 to "d"), inParts(5 to "abcd", most = 3))
        assertEquals(listOf(0 to "ab", 0 to "😀c"), inParts(0 to "ab😀c", most = 3))
    }
}
