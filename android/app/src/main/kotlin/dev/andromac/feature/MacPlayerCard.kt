// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.media.MediaMetadata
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
import dev.andromac.ui.HomeActivity

/**
 * What Music or Spotify plays on the Mac, in Android's own media controls, with their buttons and bar.
 * Only while a song is there, the screen is on and Media is shared. No sound plays here, so Android keeps
 * sending headphone buttons to the phone's own player, and [MediaBridge] leaves this session out.
 */
internal object MacPlayerCard {
    private const val CHANNEL = "mac_player"
    private const val ID = 7_411
    private val main = Handler(Looper.getMainLooper())
    private var session: MediaSession? = null
    private var shown: Protocol.MacTrack? = null
    private var watching = false

    /** The link, the Mac's player, the screen or the switch changed. */
    fun refresh(context: Context) { val app = context.applicationContext; main.post { draw(app) } }

    private fun draw(context: Context) {
        val linked = Link.state is Link.State.Connected && Link.macControllable && Store(context).syncMedia
        val on = linked && context.getSystemService(PowerManager::class.java).isInteractive
        if (on != watching) {
            watching = on
            Link.watchMac(MacPlayerCard, on, songOnly = true)
        }
        if (!linked) return hide(context)
        if (!on) return                                  // what it showed last stays until the screen is back
        val mac = Link.macSystem ?: return
        val track = mac.track?.takeIf { mac.allowed && (mac.player || mac.ask) } ?: return hide(context)
        // A song that was already paused brings no card up by itself.
        if (session == null && !track.playing) return
        if (track == shown) return
        shown = track
        show(context, track)
    }

    private fun show(context: Context, track: Protocol.MacTrack) {
        val session = session ?: MediaSession(context, "AndroMac").also {
            it.setCallback(callback, main)
            it.isActive = true
            session = it
        }
        session.setMetadata(MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_TITLE, track.title)
            .putString(MediaMetadata.METADATA_KEY_ARTIST, track.artist)
            .putLong(MediaMetadata.METADATA_KEY_DURATION, track.place?.let { (it.dur * 1000).toLong() } ?: -1)
            .build())
        var actions = PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_PLAY_PAUSE or
            PlaybackState.ACTION_SKIP_TO_NEXT or PlaybackState.ACTION_SKIP_TO_PREVIOUS
        if (track.place != null) actions = actions or PlaybackState.ACTION_SEEK_TO
        session.setPlaybackState(PlaybackState.Builder().setActions(actions).setState(
            if (track.playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
            track.position()?.let { (it * 1000).toLong() } ?: PlaybackState.PLAYBACK_POSITION_UNKNOWN,
            if (track.playing) 1f else 0f, SystemClock.elapsedRealtime(),
        ).build())
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, context.getString(R.string.channel_mac_player), NotificationManager.IMPORTANCE_LOW).apply { setShowBadge(false) })
        val open = PendingIntent.getActivity(context, ID, Intent(context, HomeActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        // Android 13 and later draws the buttons from the session; before that they are the notification's.
        fun button(icon: Int, label: Int, key: String) = Notification.Action.Builder(
            Icon.createWithResource(context, icon), context.getString(label), MacWidget.press(context, key)).build()
        manager.notify(ID, Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(track.title).setContentText(track.artist).setSubText(Store(context).pairedName)
            .setContentIntent(open).setOngoing(track.playing).setVisibility(Notification.VISIBILITY_PUBLIC)
            .addAction(button(R.drawable.ic_skip_previous, R.string.control_previous, "previous"))
            .addAction(button(if (track.playing) R.drawable.ic_pause else R.drawable.ic_play, R.string.control_play, "play"))
            .addAction(button(R.drawable.ic_skip_next, R.string.control_next, "next"))
            .setStyle(Notification.MediaStyle().setMediaSession(session.sessionToken).setShowActionsInCompactView(0, 1, 2))
            .build())
    }

    private fun hide(context: Context) {
        val old = session ?: return
        session = null
        shown = null
        old.release()
        context.getSystemService(NotificationManager::class.java).cancel(ID)
    }

    private val callback = object : MediaSession.Callback() {
        // The Mac has one key for both. Pressed only where it changes something: a late second press must not undo the first.
        override fun onPlay() { if (shown?.playing == false) press("play") }
        override fun onPause() { if (shown?.playing == true) press("play") }
        override fun onSkipToNext() = press("next")
        override fun onSkipToPrevious() = press("previous")
        override fun onSeekTo(pos: Long) { Link.send(Protocol.macControl("seek").put("to", pos / 1000.0)) }
    }

    private fun press(key: String) { Link.send(Protocol.macControl("media").put("key", key)) }
}
