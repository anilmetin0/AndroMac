// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.Protocol.Media
import dev.andromac.core.Protocol.MediaAction
import dev.andromac.core.Protocol.MediaUpdate
import org.json.JSONObject
import java.util.Base64
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class MediaTest {
    private val song = Media(true, true, "Song", "Artist", "Album", "App", "pkg")
    private val stopped = Media(active = false)

    private fun MediaUpdate.parsed() = JSONObject(json().decodeToString())

    @Test fun playerTextIsQuotedAndCoverBytesRoundTrip() {
        val text = "Türkçe / 🎧\n\",\"art\":\"injected"
        val track = song.copy(title = text, actions = listOf(MediaAction(text, text, "//8=")))
        for (length in listOf(1, 2, 3, 32 * 1024)) {
            val bytes = ByteArray(length) { (it - 1).toByte() }
            val update = track.updateAfter(null) { bytes }!!
            val fields = update.parsed()
            assertEquals(text, fields.getString("title"))
            val button = fields.getJSONArray("actions").getJSONObject(0)
            assertEquals(text, button.getString("id"))
            assertEquals(text, button.getString("name"))
            assertEquals("//8=", button.getString("icon"))
            assertEquals(Base64.getEncoder().encodeToString(bytes), fields.getString("art"))
        }
    }

    @Test fun identicalCallbacksAfterACoverDoNotSendAnArtlessDuplicate() {
        val first = song.updateAfter(null) { byteArrayOf(-1, -1) }!!.parsed()
        assertEquals("//8=", first.getString("art"))
        assertEquals("media", first.getString("t"))
        assertNull(song.copy().updateAfter(song) { error("duplicate") })
        val paused = song.copy(playing = false).updateAfter(song) { error("same track") }!!.parsed()
        assertFalse(paused.getBoolean("playing"))
        assertFalse(paused.has("art"))
        val action = MediaAction("shuffle", "Karıştır", "png")
        val buttons = song.copy(actions = listOf(action))
        val update = buttons.updateAfter(song) { error("same track") }!!.parsed()
        assertEquals("png", update.getJSONArray("actions").getJSONObject(0).getString("icon"))
        val changed = buttons.copy(actions = listOf(action.copy(icon = "new")))
        assertTrue(changed.updateAfter(buttons) { error("same track") }!!.parsed().has("actions"))
    }

    @Test fun aCoverThatArrivesAfterTheTitleIsStillSent() {
        val covered = song.copy(cover = true)
        assertEquals("//8=", covered.updateAfter(song) { byteArrayOf(-1, -1) }!!.parsed().getString("art"))
        assertNull(covered.copy().updateAfter(covered) { error("already sent") })
        assertFalse(covered.copy(playing = false).updateAfter(covered) { error("already sent") }!!.parsed().has("art"))
    }

    @Test fun stopReconnectAndEveryTrackFieldResetTheCover() {
        val inactive = stopped.updateAfter(song) { error("stopped") }!!.parsed()
        assertEquals(2, inactive.length())
        assertFalse(inactive.getBoolean("active"))
        assertNull(stopped.updateAfter(stopped) { error("duplicate") })
        for (previous in listOf(null, stopped, song.copy(title = "Other"), song.copy(pkg = "other"),
            song.copy(artist = "Other"), song.copy(album = "Other"))) {
            assertEquals("//8=", song.updateAfter(previous) { byteArrayOf(-1, -1) }!!.parsed().getString("art"))
        }
        assertFalse(song.updateAfter(null) { null }!!.parsed().has("art"))
    }

    @Test fun thePositionIsSentAgainOnlyAfterAJump() {
        fun at(position: Long, time: Long) = song.copy(progress = Media.Progress(position, 200_000, 1f, true, time))
        val first = at(10_000, 0)
        assertEquals(10_000, first.updateAfter(null) { null }!!.parsed().getLong("position"))
        assertNull(at(40_300, 30_000).updateAfter(first) { error("as expected") })
        assertEquals(90_000, at(90_000, 30_000).updateAfter(first) { error("same track") }!!.parsed().getLong("position"))
        val paused = first.copy(playing = false)
        assertNull(at(10_000, 60_000).copy(playing = false).updateAfter(paused) { error("still paused") })
    }
}
