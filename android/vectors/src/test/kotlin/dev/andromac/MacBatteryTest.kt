// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.NotificationImage
import dev.andromac.core.Protocol
import org.json.JSONObject
import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class MacBatteryTest {
    /** An older Mac does not say what it looks like, and a newer one could name a shape this phone does not know. */
    @Test fun macShape() {
        assertEquals(Protocol.MacShape.IMAC, Protocol.MacShape.of("imac"))
        for (unknown in listOf(null, "", "IMAC", "vision")) assertEquals(Protocol.MacShape.NOTCH, Protocol.MacShape.of(unknown))
    }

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

    @Test fun readsWhatThePlayerTakes() {
        fun read(json: String) = Protocol.readMacSystem(JSONObject(json)).let { it.player to it.ask }
        assertEquals(true to false, read("""{"allowed":true,"pointer":false,"player":true}"""))
        assertEquals(false to true, read("""{"allowed":true,"pointer":false,"player":false,"ask":true}"""))
        // An older Mac sends neither.
        assertEquals(true to false, read("""{"allowed":true,"pointer":true}"""))
        assertEquals(false to false, read("""{"allowed":true,"pointer":false}"""))
    }

    @Test fun countsOnFromTheMacsPlace() {
        fun track(rest: String) = Protocol.readMacSystem(JSONObject("""{"allowed":true,"track":{"title":"Sunlight",$rest}}"""), now = 1_000).track!!
        val song = track(""""playing":true,"pos":10,"dur":200.5""")
        assertEquals(12.5, song.position(3_500))
        assertEquals(200.5, song.position(999_000))
        val paused = song.toggled(3_500)
        assertEquals(12.5, paused.position(9_000))
        assertEquals(13.5, paused.toggled(9_000).position(10_000))
        assertEquals(101.0, song.movedTo(100.0, 5_000).position(6_000))
        for (bad in listOf(""""playing":true""", """"pos":10""", """"pos":-1,"dur":200""", """"pos":0,"dur":0""", """"pos":"x","dur":200""", """"pos":0,"dur":1e9"""))
            assertNull(track(bad).place)
    }

    @Test fun `a cover is taken from the message and a wrong one is left out`() {
        fun art(value: String) = Protocol.readMacSystem(JSONObject("""{"allowed":true,"track":{"title":"Sunlight","playing":true,"art":"$value"}}""")).track!!.art
        assertEquals(listOf<Byte>(1, 2, 3), art("AQID")?.toList())
        assertNull(art("not base64!"))
        assertNull(art("A".repeat(NotificationImage.MAX_BASE64 + 4)))
    }

    @Test fun `a song that only goes on has nothing new to show`() {
        fun track(rest: String, now: Long) = Protocol.readMacSystem(JSONObject("""{"allowed":true,"track":{"title":"Sunlight",$rest}}"""), now).track!!
        val song = track(""""playing":true,"pos":10,"dur":200""", 1_000)
        assertEquals(true, song.goesOn(track(""""playing":true,"pos":14.6,"dur":200""", 6_000), 6_000))
        assertEquals(false, song.goesOn(track(""""playing":true,"pos":60,"dur":200""", 6_000), 6_000))
        assertEquals(false, song.goesOn(track(""""playing":false,"pos":15,"dur":200""", 6_000), 6_000))
        assertEquals(false, song.goesOn(track(""""playing":true,"pos":15,"dur":210""", 6_000), 6_000))
    }

    /** The Mac's `KeptBatteryTests` checks the same rule. */
    @Test fun `an estimate runs on while the Mac is away and ends`() {
        val kept = Protocol.MacBattery(64, charging = false, onAC = false, minutesLeft = 90)
        assertEquals(60, kept.aged(30 * 60_000L).minutesLeft)
        assertNull(kept.aged(90 * 60_000L).minutesLeft)
        assertEquals(90, kept.aged(-1).minutesLeft)
        assertNull(kept.aged(Long.MAX_VALUE).minutesLeft)
    }

    @Test fun `the Mac says when only its own permission is missing`() {
        assertEquals(true, Protocol.readMacSystem(JSONObject("""{"allowed":true,"pointer_ask":true}""")).pointerAsk)
        assertEquals(false, Protocol.readMacSystem(JSONObject("""{"allowed":true}""")).pointerAsk)
        // Only an AndroMac from the Mac App Store says that it cannot lock.
        assertEquals(true, Protocol.readMacSystem(JSONObject("""{"allowed":true}""")).lock)
        assertEquals(false, Protocol.readMacSystem(JSONObject("""{"allowed":true,"lock":false}""")).lock)
    }

    @Test
    fun `shuffle and repeat come together and follow a press`() {
        fun track(rest: String) = Protocol.readMacSystem(JSONObject("""{"allowed":true,"track":{"title":"Sunlight","playing":true$rest}}""")).track!!
        assertNull(track("").order)
        assertNull(track(""","shuffle":true,"repeat":"twice"""").order)
        val song = track(""","shuffle":true,"repeat":"one"""")
        assertEquals(Protocol.MacTrack.Order(true, Protocol.MacTrack.Repeat.ONE), song.order)
        assertEquals(false, song.pressed("shuffle").order?.shuffle)
        assertEquals(Protocol.MacTrack.Repeat.OFF, song.pressed("repeat").order?.repeat)
        assertEquals(false, song.goesOn(song.pressed("repeat")))
    }
}
