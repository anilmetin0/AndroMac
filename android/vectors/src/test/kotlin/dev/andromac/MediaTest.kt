package dev.andromac

import dev.andromac.core.Protocol.Media
import dev.andromac.core.Protocol.MediaAction
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class MediaTest {
    private val song = Media(true, true, "Song", "Artist", "Album", "App", "pkg")
    private val stopped = Media(active = false)

    @Test fun identicalCallbacksAfterACoverDoNotSendAnArtlessDuplicate() {
        val first = song.updateAfter(null) { "cover" }!!
        assertEquals("cover", first.getString("art"))
        assertEquals("media", first.getString("t"))
        assertNull(song.copy().updateAfter(song) { error("duplicate") })
        val paused = song.copy(playing = false).updateAfter(song) { error("same track") }!!
        assertFalse(paused.getBoolean("playing"))
        assertFalse(paused.has("art"))
        val action = MediaAction("shuffle", "Karıştır", "png")
        val buttons = song.copy(actions = listOf(action))
        val update = buttons.updateAfter(song) { error("same track") }!!
        assertEquals("png", update.getJSONArray("actions").getJSONObject(0).getString("icon"))
        val changed = buttons.copy(actions = listOf(action.copy(icon = "new")))
        assertTrue(changed.updateAfter(buttons) { error("same track") }!!.has("actions"))
    }

    @Test fun stopReconnectAndEveryTrackFieldResetTheCover() {
        val inactive = stopped.updateAfter(song) { error("stopped") }!!
        assertEquals(2, inactive.length())
        assertFalse(inactive.getBoolean("active"))
        assertNull(stopped.updateAfter(stopped) { error("duplicate") })
        for (previous in listOf(null, stopped, song.copy(title = "Other"), song.copy(pkg = "other"),
            song.copy(artist = "Other"), song.copy(album = "Other"))) {
            assertEquals("cover", song.updateAfter(previous) { "cover" }!!.getString("art"))
        }
        assertFalse(song.updateAfter(null) { null }!!.has("art"))
    }
}
