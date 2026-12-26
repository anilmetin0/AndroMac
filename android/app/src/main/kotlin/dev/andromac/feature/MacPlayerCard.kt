// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.graphics.drawable.Icon
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.VolumeProvider
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.Store

/**
 * What Music or Spotify plays on the Mac, in Android's own media controls, with their buttons and bar.
 * Only while a song is there, the screen is on and Media is shared. No sound plays here, so Android keeps
 * sending headphone buttons to the phone's own player, and [MediaBridge] leaves this session out. While the
 * song plays the volume buttons set the Mac's volume, as they do for a television the phone casts to.
 */
internal object MacPlayerCard {
    private const val CHANNEL = "mac_player"
    private const val ID = 7_411
    /** One press of the button: macOS has sixteen steps too. */
    private const val STEP = 6
    private const val SETTLE = 700L
    private val main = Handler(Looper.getMainLooper())
    private var session: MediaSession? = null
    private var shown: Protocol.MacTrack? = null
    /** What the Mac was asked for: null for nothing, true for the song alone, false for the volume too. */
    private var watching: Boolean? = null
    private var volume: VolumeProvider? = null
    /** When the volume was last set from here. */
    private var turned = 0L
    /** What the Mac goes back to when it is no longer muted. */
    private var muted: Int? = null

    /** The link, the Mac's player, the screen or the switch changed. */
    fun refresh(context: Context) { val app = context.applicationContext; main.post { draw(app) } }

    private fun draw(context: Context) {
        val store = Store(context)
        val linked = Link.state is Link.State.Connected && Link.macControllable == true && store.syncMedia && store.showMacSong
        val on = linked && context.getSystemService(PowerManager::class.java).isInteractive
        watch(on, store)
        if (!linked) return hide(context)
        // With the screen off the card stays as it was, and the buttons are the phone's: the Mac says nothing then.
        if (!on) return turn(null, false)
        val mac = Link.macSystem ?: return
        val track = mac.track?.takeIf { mac.allowed && (mac.player || mac.ask) } ?: return hide(context)
        // A song that was already paused brings no card up by itself.
        if (session == null && !track.playing) return
        if (shown?.goesOn(track) != true) {
            shown = track
            show(context, track)
            watch(true, store)
        }
        turn(mac.volume.takeIf { track.playing && store.macVolumeKeys }, mac.muted)
    }

    /** The Mac reports its volume only while a song plays there; otherwise the song is enough. */
    private fun watch(on: Boolean, store: Store) {
        val songOnly = if (on) !(store.macVolumeKeys && shown?.playing == true) else null
        if (songOnly == watching) return
        watching = songOnly
        Link.watchMac(MacPlayerCard, on, songOnly != false)
    }

    /** The volume buttons are the Mac's at [level], or the phone's own again without one. */
    private fun turn(level: Int?, quiet: Boolean) {
        val session = session ?: return
        if (level == null) {
            if (volume != null) session.setPlaybackToLocal(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build())
            volume = null
            return
        }
        val now = if (quiet) 0 else level
        if (SystemClock.elapsedRealtime() - turned > SETTLE) muted = level.takeIf { quiet }
        val known = volume
        if (known == null) {
            volume = object : VolumeProvider(VOLUME_CONTROL_ABSOLUTE, 100, now) {
                override fun onSetVolumeTo(volume: Int) = set(volume)
                override fun onAdjustVolume(direction: Int) {
                    when (direction) {
                        // The first press up only brings a muted Mac back to where it was, as its own key does.
                        AudioManager.ADJUST_RAISE -> if (muted != null) mute(false) else set(currentVolume + STEP)
                        AudioManager.ADJUST_LOWER -> if (muted == null) set(currentVolume - STEP)
                        AudioManager.ADJUST_MUTE -> mute(true)
                        AudioManager.ADJUST_UNMUTE -> mute(false)
                        AudioManager.ADJUST_TOGGLE_MUTE -> mute(muted == null)
                    }
                }
                private fun set(to: Int) {
                    val value = to.coerceIn(0, 100)
                    turned = SystemClock.elapsedRealtime()
                    muted = null
                    currentVolume = value
                    Link.send(Protocol.macControl("volume").put("value", value))
                }
                private fun mute(on: Boolean) {
                    if (on == (muted != null)) return
                    turned = SystemClock.elapsedRealtime()
                    val level = muted ?: currentVolume
                    muted = level.takeIf { on }
                    currentVolume = if (on) 0 else level
                    Link.send(Protocol.macControl("mute").put("on", on))
                }
            }.also(session::setPlaybackToRemote)
        } else if (known.currentVolume != now && SystemClock.elapsedRealtime() - turned > SETTLE) {
            // While it is being turned here, the Mac's answers are a step behind.
            known.currentVolume = now
        }
    }

    /** The cover as a picture, kept while it is the same one: for the card and the home screen. Main thread only. */
    private var cover: Pair<ByteArray, Bitmap>? = null

    internal fun picture(art: ByteArray?): Bitmap? {
        if (art == null) return null
        cover?.let { if (it.first === art) return it.second }
        return art.macCover()?.also { cover = art to it }
    }

    private fun show(context: Context, track: Protocol.MacTrack) {
        val picture = picture(track.art)
        val session = session ?: MediaSession(context, "AndroMac").also {
            it.setCallback(Buttons(context), main)
            it.isActive = true
            session = it
        }
        session.setMetadata(MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_TITLE, track.title)
            .putString(MediaMetadata.METADATA_KEY_ARTIST, track.artist)
            .putLong(MediaMetadata.METADATA_KEY_DURATION, track.place?.let { (it.dur * 1000).toLong() } ?: -1)
            .putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, picture)
            .build())
        var actions = PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_PLAY_PAUSE or
            PlaybackState.ACTION_SKIP_TO_NEXT or PlaybackState.ACTION_SKIP_TO_PREVIOUS
        if (track.place != null) actions = actions or PlaybackState.ACTION_SEEK_TO
        val order = track.order?.takeIf { Link.macSystem?.player == true }
        fun PlaybackState.Builder.mode(key: String, label: Int, icon: Int) = addCustomAction(key, context.getString(label), icon)
        session.setPlaybackState(PlaybackState.Builder().setActions(actions).apply {
            if (order == null) return@apply
            mode("shuffle", R.string.control_shuffle, if (order.shuffle) R.drawable.ic_shuffle_on else R.drawable.ic_shuffle)
            mode("repeat", R.string.control_repeat, when (order.repeat) {
                Protocol.MacTrack.Repeat.OFF -> R.drawable.ic_repeat
                Protocol.MacTrack.Repeat.ALL -> R.drawable.ic_repeat_on
                Protocol.MacTrack.Repeat.ONE -> R.drawable.ic_repeat_one_on
            })
        }.setState(
            if (track.playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
            track.position()?.let { (it * 1000).toLong() } ?: PlaybackState.PLAYBACK_POSITION_UNKNOWN,
            if (track.playing) 1f else 0f, SystemClock.elapsedRealtime(),
        ).build())
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, context.getString(R.string.channel_mac_player), NotificationManager.IMPORTANCE_LOW).apply { setShowBadge(false) })
        val open = PendingIntent.getActivity(context, ID, MacWidget.home(context), PendingIntent.FLAG_IMMUTABLE)
        // Android 13 and later draws the buttons from the session; before that they are the notification's.
        fun button(icon: Int, label: Int, key: String) = Notification.Action.Builder(
            Icon.createWithResource(context, icon), context.getString(label), MacWidget.press(context, key)).build()
        manager.notify(ID, Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification).setLargeIcon(picture)
            .setContentTitle(track.title).setContentText(track.artist).setSubText(Store(context).pairedName)
            .setContentIntent(open).setOngoing(track.playing).setVisibility(Notification.VISIBILITY_PUBLIC)
            .addAction(button(R.drawable.ic_skip_previous, R.string.control_previous, "previous"))
            .addAction(button(if (track.playing) R.drawable.ic_pause else R.drawable.ic_play, R.string.control_play, "play"))
            .addAction(button(R.drawable.ic_skip_next, R.string.control_next, "next"))
            .setStyle(Notification.MediaStyle().setMediaSession(session.sessionToken).setShowActionsInCompactView(0, 1, 2))
            .build())
    }

    /** One that outlived its process: nothing here answers its buttons any more. */
    fun clearStale(context: Context) {
        if (session == null) context.getSystemService(NotificationManager::class.java).cancel(ID)
    }

    private fun hide(context: Context) {
        cover = null
        val old = session ?: return
        session = null
        shown = null
        volume = null
        old.release()
        context.getSystemService(NotificationManager::class.java).cancel(ID)
    }

    private class Buttons(private val context: Context) : MediaSession.Callback() {
        // The Mac has one key for both. Pressed only where it changes something: a late second press must not undo the first.
        override fun onPlay() { if (shown?.playing == false) toggle() }
        override fun onPause() { if (shown?.playing == true) toggle() }
        override fun onSkipToNext() = press("next")
        override fun onSkipToPrevious() = press("previous")
        override fun onCustomAction(action: String, extras: android.os.Bundle?) {
            if (action != "shuffle" && action != "repeat") return
            press(action)
            expect { pressed(action) }
        }
        override fun onSeekTo(pos: Long) {
            Link.send(Protocol.macControl("seek").put("to", pos / 1000.0))
            expect { movedTo(pos / 1000.0) }
        }

        private fun toggle() {
            press("play")
            expect { toggled() }
        }

        /** Shown at once; the Mac's own report replaces it, and one that says nothing did not do it. */
        private fun expect(change: Protocol.MacTrack.() -> Protocol.MacTrack) {
            val track = shown?.change() ?: return
            shown = track
            show(context, track)
            main.postDelayed({ draw(context) }, 2_500)
        }
    }

    private fun press(key: String) { Link.send(Protocol.macControl("media").put("key", key)) }
}

/** The Mac sends 1024 px at most; anything larger is not drawn. */
internal fun ByteArray.macCover(): Bitmap? {
    val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(this, 0, size, options)
    if (options.outWidth !in 1..1024 || options.outHeight !in 1..1024) return null
    // Drawn far smaller than it is: without mipmaps its fine lines would break up.
    return BitmapFactory.decodeByteArray(this, 0, size)?.apply { setHasMipMap(true) }
}
