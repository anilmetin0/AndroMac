// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.Protocol.SystemState
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

class SystemStateTest {
    private val base = SystemState("normal", 4, 15, true, false, mapOf("ring" to (2 to 7)))

    @Test fun everyReportedChangeAffectsEquality() {
        assertEquals(base, base.copy(streams = mapOf("ring" to (2 to 7))))
        for (changed in listOf(
            base.copy(ringer = "silent"), base.copy(volume = 3), base.copy(volumeMax = 16),
            base.copy(canSilence = false), base.copy(wirelessDebugging = true),
            base.copy(streams = mapOf("ring" to (3 to 7))), base.copy(streams = mapOf("ring" to (2 to 8))),
            base.copy(streams = mapOf("alarm" to (2 to 7))), base.copy(streams = emptyMap()),
            base.copy(dnd = true), base.copy(nextAlarm = 1_798_000_000), base.copy(wallpaper = 7), base.copy(debuggingSwitch = false),
        )) assertNotEquals(base, changed)
    }

    @Test fun preservesWireFieldsAndOmitsEmptyStreams() {
        val msg = base.json()
        assertEquals("system", msg.getString("t"))
        assertEquals("normal", msg.getString("ringer"))
        assertEquals(4, msg.getInt("volume"))
        assertEquals(15, msg.getInt("volume_max"))
        assertTrue(msg.getBoolean("can_silence"))
        assertFalse(msg.getBoolean("wireless_debugging"))
        assertEquals("[2,7]", msg.getJSONObject("streams").getJSONArray("ring").toString())
        assertFalse(base.copy(streams = emptyMap()).json().has("streams"))
        assertFalse(msg.getBoolean("dnd"))
        assertTrue(base.copy(dnd = true).json().getBoolean("dnd"))
        assertFalse(msg.has("unlocked"))
        assertFalse(msg.has("next_alarm"))
        assertFalse(msg.has("wallpaper"))
        assertFalse(msg.has("debugging_switch"))
        assertFalse(base.copy(debuggingSwitch = false).json().getBoolean("debugging_switch"))
        assertEquals(7, base.copy(wallpaper = 7).json().getInt("wallpaper"))
        assertEquals(1_798_000_000, base.copy(nextAlarm = 1_798_000_000).json().getLong("next_alarm"))
        assertEquals(1_798_000_000, base.copy(unlocked = 1_798_000_000).json().getLong("unlocked"))
    }
}
