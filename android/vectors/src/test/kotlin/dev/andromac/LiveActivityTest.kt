// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.LiveActivity
import dev.andromac.core.Protocol
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class LiveActivityTest {
    private val tea = LiveActivity("k", "Clock", "com.clock", title = "Tea",
        timer = LiveActivity.Timer(down = true, zero = 100_000))

    @Test
    fun aRunningTimerIsSentAsWhatItReadsNow() {
        assertEquals(40_000, tea.json(now = 60_000).getJSONObject("timer").getLong("ms"))
        val stopwatch = tea.copy(timer = LiveActivity.Timer(down = false, zero = 10_000))
        assertEquals(50_000, stopwatch.json(now = 60_000).getJSONObject("timer").getLong("ms"))
        // Past its end a countdown keeps counting, below zero.
        assertEquals(-5_000, tea.json(now = 105_000).getJSONObject("timer").getLong("ms"))
    }

    @Test
    fun aPausedTimerKeepsItsValue() {
        val paused = tea.copy(timer = LiveActivity.Timer(down = true, paused = 7_000)).json(now = 999_999)
        assertEquals(7_000, paused.getJSONObject("timer").getLong("ms"))
        assertTrue(paused.getJSONObject("timer").getBoolean("paused"))
    }

    @Test
    fun clockJitterIsNotAChangeANewEndIs() {
        assertTrue(tea.same(tea.copy(timer = LiveActivity.Timer(down = true, zero = 100_004))))
        assertFalse(tea.same(tea.copy(timer = LiveActivity.Timer(down = true, zero = 160_000))))
        assertFalse(tea.same(tea.copy(timer = null)))
        assertFalse(tea.copy(timer = null).same(tea))
        assertFalse(tea.same(tea.copy(text = "Kitchen")))
        assertFalse(tea.same(null))
    }

    @Test
    fun progressIsWholePercent() {
        assertEquals(33, LiveActivity.percent(1, 3, false))
        assertEquals(100, LiveActivity.percent(9, 3, false))
        assertEquals(0, LiveActivity.percent(-1, 3, false))
        assertEquals(99, LiveActivity.percent(Int.MAX_VALUE - 1, Int.MAX_VALUE, false))
        assertNull(LiveActivity.percent(0, 0, false))
        assertEquals(LiveActivity.INDETERMINATE, LiveActivity.percent(0, 0, true))
    }

    @Test
    fun aPausedClocksTextIsReadBack() {
        assertEquals(240_000, LiveActivity.millis("04:00"))
        assertEquals(3_723_000, LiveActivity.millis(" 1:02:03 "))
        assertEquals(249_000, LiveActivity.millis("\u0664:\u0660\u0669"))
        // Samsung's stopped stopwatch
        assertEquals(65_000, LiveActivity.millis("01:05.43"))
        assertEquals(65_000, LiveActivity.millis("01:05,43"))
        assertEquals(0, LiveActivity.millis("00:00:00"))
        for (bad in listOf("", "12", "4:-1", "a:b", "1:2:3:4", "99999999999:00")) assertNull(LiveActivity.millis(bad))
    }

    @Test
    fun updatesAreAtLeastTwoSecondsApart() {
        assertEquals(100, LiveActivity.wait(lastSent = null, now = 5_000))
        assertEquals(1_500, LiveActivity.wait(lastSent = 4_500, now = 5_000))
        assertEquals(100, LiveActivity.wait(lastSent = 1_000, now = 5_000))
        assertEquals(40, LiveActivity.wait(lastSent = 0, now = 5_000))           // someone paused it
        assertEquals(2_000, LiveActivity.wait(lastSent = 9_000, now = 5_000))      // the clock was set back
    }

    @Test
    fun aCallSaysWhichButtonIsWhich() {
        val json = LiveActivity(
            "id", "Phone", "dialer", call = LiveActivity.Call.RINGING,
            actions = listOf(Protocol.Action("Decline", false, call = Protocol.CallButton.END), Protocol.Action("Text", false)),
        ).json(0)
        assertEquals("ringing", json.getString("call"))
        assertEquals("end", json.getJSONArray("actions").getJSONObject(0).getString("call"))
        assertFalse(json.getJSONArray("actions").getJSONObject(1).has("call"))
    }

    @Test
    fun onlyWhatRingsNowIsAnAlarm() {
        val google = "com.google.android.deskclock"
        val samsung = LiveActivity.ONE_UI_CLOCK
        fun rings(pkg: String, alarm: Boolean, none: Boolean = false, full: Boolean = false, counts: Boolean = false, sound: Boolean = false) =
            LiveActivity.rings(pkg, alarm, none, full, counts) { sound }
        assertTrue(rings(google, alarm = true, full = true))
        assertTrue(rings("org.other.clock", alarm = true, full = true))
        // DeskClock gives a timer that is over no category, and one that still runs the alarm's.
        assertTrue(rings(google, alarm = false, none = true, full = true))
        assertFalse(rings(google, alarm = true, sound = true))
        assertFalse(rings("org.other", alarm = false, none = true, full = true))
        // One UI has no full-screen notification: the sound says it, except beside a running stopwatch.
        assertTrue(rings(samsung, alarm = false, sound = true))
        assertFalse(rings(samsung, alarm = true))
        assertFalse(rings(samsung, alarm = false, counts = true, sound = true))
        assertTrue(LiveActivity("k", "Clock", google, alarm = true).json(0).getBoolean("alarm"))
    }

    @Test
    fun emptyFieldsStayOffTheWireAndLongOnesAreCut() {
        val json = LiveActivity("k", "Clock", "com.clock").json(0)
        assertEquals(setOf("t", "id", "app", "pkg"), json.keySet())
        assertEquals(LiveActivity.MAX_TEXT, tea.copy(text = "x".repeat(5000)).json(0).getString("text").length)
    }
}
