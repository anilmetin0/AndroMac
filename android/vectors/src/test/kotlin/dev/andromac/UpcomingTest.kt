// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.Protocol
import dev.andromac.core.Upcoming
import org.json.JSONObject
import java.time.ZoneId
import java.time.ZonedDateTime
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class UpcomingTest {
    private val now = ZonedDateTime.of(2026, 12, 25, 9, 20, 0, 0, ZoneId.of("Europe/Istanbul"))
    private fun at(hour: Int, minute: Int) = now.withHour(hour).withMinute(minute)

    @Test fun theNextAlarmIsNamedOnEitherClock() {
        val alarm = at(15, 30)
        for (words in listOf("Dismiss upcoming alarm?\n15:30", "Fri 3:30 PM - Tea", "3:30\u202FPM", "15.30", "\u0661\u0665:\u0663\u0660"))
            assertTrue(Upcoming.names(words, alarm), words)
        for (words in listOf("", "15:31", "115:30", "15:300", "Missed alarm")) assertFalse(Upcoming.names(words, alarm), words)
    }

    @Test fun anEventsTimeIsItsStart() {
        fun start(text: String) = Upcoming.start(text, now)
        val expected = mapOf(
            "15:30" to at(15, 30), "15:30 \u2013 16:30" to at(15, 30), "3:30\u202F\u2013\u202F4:30 PM" to at(15, 30),
            "11:30 AM - 1:00 PM" to at(11, 30), "11:30 \u2013 12:30 PM" to at(11, 30), "12:15 p.m." to at(12, 15),
            "10:00 \u2013 11:00\nRoom 4" to at(10, 0),
        )
        for ((text, time) in expected) assertEquals(time.toInstant().toEpochMilli(), start(text), text)
    }

    @Test fun anythingElseIsNotGuessed() {
        for (text in listOf("", "Room 4", "Tomorrow, 10:00", "10:00, Tomorrow", "10:00 \u2013 11:00, Room 4", "Sat 10:00", "25:10",
            "13:00 PM", "10:75", "9:00", "9:20", "10:00 11:00 12:00")) assertNull(Upcoming.start(text, now), text)
    }

    @Test fun theStartIsOptionalOnTheWire() {
        fun json(startsIn: Long?) = JSONObject(String(Protocol.notification("k", "Clock", "c", "t", "x", silent = false, redacted = false, actions = emptyList(), startsIn = startsIn).json()))
        assertEquals(60_000, json(60_000).getLong("starts_in"))
        assertFalse(json(null).has("starts_in"))
    }
}
