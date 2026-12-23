// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.Protocol
import org.json.JSONObject
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class MacBatteryTest {
    @Test fun wireFormat() {
        val json = """{"t":"mac_battery","level":64,"charging":true,"on_ac":true}"""
        val battery = Protocol.MacBattery(64, charging = true, onAC = true)
        assertEquals(battery, Protocol.readMacBattery(JSONObject(json)))
        assertEquals(battery, Protocol.readMacBattery(JSONObject(battery.json().toString())))
        for (invalid in listOf(
            json.replace("64", "101"),
            json.replace("64", "64.5"),
            json.replace("64", "\"64\""),
            json.replace("mac_battery", "battery"),
            json.replace("on_ac", "ac"),
            json.replace("true", "\"true\""),
        )) {
            assertNull(Protocol.readMacBattery(JSONObject(invalid)), invalid)
        }
    }

    @Test fun timeLeft() {
        val known = Protocol.MacBattery(64, charging = true, onAC = true, minutesLeft = 47)
        assertEquals(known, Protocol.readMacBattery(JSONObject(known.json().toString())))
        for (bad in listOf("-1", "0", "99999", "\"x\"")) {
            val json = """{"t":"mac_battery","level":64,"charging":true,"on_ac":true,"minutes_left":$bad}"""
            assertEquals(known.copy(minutesLeft = null), Protocol.readMacBattery(JSONObject(json)), bad)
        }
    }

    @Test fun formatsChargeAndPowerState() {
        val battery = Protocol.MacBattery(64, charging = true, onAC = true)
        assertEquals(
            "MacBook Pro · 64% · charging",
            battery.label("MacBook Pro", Locale.ENGLISH, "charging", "plugged in"),
        )
        assertEquals(
            "64% · charging",
            battery.label(null, Locale.ENGLISH, "charging", "plugged in"),
        )
        assertEquals(
            "MacBook Pro · %64 · prize takılı",
            battery.copy(charging = false).label("MacBook Pro", Locale.forLanguageTag("tr"), "şarj oluyor", "prize takılı"),
        )
        assertEquals(
            "MacBook Pro · 64%",
            battery.copy(charging = false, onAC = false).label("MacBook Pro", Locale.ENGLISH, "charging", "plugged in"),
        )
    }

    @Test fun readsWhatTheMacPlays() {
        val track = Protocol.readMacSystem(JSONObject("""{"allowed":true,"track":{"title":"Sunlight","artist":"Hozier","playing":true}}""")).track
        assertEquals(Protocol.MacTrack("Sunlight", "Hozier", playing = true), track)
        assertNull(Protocol.readMacSystem(JSONObject("""{"allowed":true}""")).track)
        assertNull(Protocol.readMacSystem(JSONObject("""{"allowed":true,"track":{"artist":"Hozier"}}""")).track)
    }
}
