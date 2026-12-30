// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.content.ComponentName
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.util.Base64
import dev.andromac.BuildConfig
import dev.andromac.core.Journal
import dev.andromac.core.Link
import dev.andromac.core.NotificationImage
import dev.andromac.core.Protocol
import dev.andromac.core.Store
import java.io.ByteArrayOutputStream

/**
 * Mirrors the playing track to the Mac and forwards transport commands from the Mac to the
 * session.
 *
 * [MediaSessionManager] opens up via the notification listener permission — no extra
 * permission, it reuses the [NotificationRelay] access that was already granted. Without it
 * a SecurityException is thrown; the bridge then stays silently disabled.
 *
 * Energy (PROTOCOL §6.10): fully event-driven. `MediaController.Callback` fires only when
 * the track or the playback state changes; sends are coalesced over 100 ms and an identical
 * body is never re-sent. The playback position goes with those messages and after a seek; the
 * Mac counts on from it, so there is no message per second.
 */
class MediaBridge(context: Context, private val store: Store) {

    /** Its own thread: covers and icons are scaled and compressed here. */
    private val thread = HandlerThread("andromac-media").apply { start() }
    private val handler = Handler(thread.looper)
    private val manager = context.getSystemService(MediaSessionManager::class.java)
    private val component = ComponentName(context, NotificationRelay::class.java)

    // The Context itself is NOT HELD IN A FIELD: [active] is static and that chain triggers
    // a leak warning. All we actually need is package-name resolution.
    private val packages = context.applicationContext.packageManager

    private var controller: MediaController? = null
    private var others = emptyList<MediaController>()
    private var registered = false
    private var lastSent: Protocol.Media? = null
    private var lastShape: PlaybackShape? = null

    // Position ticks usually change nothing. Snapshot only on a change, without retaining
    // the session's PlaybackState, extras or mutable list of custom actions.
    private class PlaybackShape(state: PlaybackState?) {
        private val status = state?.state ?: -1
        private val actions = state?.actions ?: 0L
        private val buttons = state?.customActions.orEmpty().map { it.action to it.icon }
        private val progress = state?.let { progress(it, Long.MAX_VALUE) }

        fun matches(state: PlaybackState?): Boolean {
            if (status != (state?.state ?: -1) || actions != (state?.actions ?: 0L)) return false
            if (state != null && progress != null &&
                !progress(state, Long.MAX_VALUE).follows(progress, status == PlaybackState.STATE_PLAYING)
            ) return false
            val current = state?.customActions.orEmpty()
            if (buttons.size != current.size) return false
            for (i in buttons.indices) {
                val button = current[i]
                if (buttons[i].first != button.action || buttons[i].second != button.icon) return false
            }
            return true
        }
    }

    private var pending: Runnable? = null
    /** Until then the Mac waits for what its button did. */
    private var hurryUntil = 0L
    private var warned = false

    private val sessionsListener =
        MediaSessionManager.OnActiveSessionsChangedListener { onSessions(it.orEmpty()) }

    private val callback = object : MediaController.Callback() {
        override fun onMetadataChanged(metadata: MediaMetadata?) = schedule()
        /**
         * Players report position updates through here too. Only a change of the state or of
         * the available actions can change what the Mac shows, so the rest is dropped before
         * any work is scheduled.
         */
        override fun onPlaybackStateChanged(state: PlaybackState?) {
            // A player's own buttons count too: Spotify swaps its shuffle and like icons in place.
            if (lastShape?.matches(state) == true) return
            lastShape = PlaybackShape(state)
            if (state?.state != PlaybackState.STATE_PLAYING && others.any(::plays)) return choose()
            schedule()
        }
        override fun onSessionDestroyed() {
            controller = null
            schedule()
        }
    }

    /** For [others]: Android says when a session comes or goes, not when one that was there gets a song or plays it. */
    private val waiting = object : MediaController.Callback() {
        override fun onMetadataChanged(metadata: MediaMetadata?) { if (controller == null && metadata != null) choose() }
        override fun onPlaybackStateChanged(state: PlaybackState?) {
            if (state?.state == PlaybackState.STATE_PLAYING && controller?.let(::plays) != true) choose()
        }
    }

    private fun plays(c: MediaController) = c.playbackState?.state == PlaybackState.STATE_PLAYING

    private fun choose() = onSessions(listOfNotNull(controller) + others)

    /** When the session comes up. Called from the service thread. */
    fun start() {
        handler.post {
            active = this
            lastSent = null
            lastShape = null
            register()
        }
    }

    /** When the link drops. The listener is released: waking up while disconnected is pointless. */
    fun stop() {
        handler.post {
            if (active === this) active = null
            unregister()
            lastSent = null
            lastShape = null
        }
    }

    /** The service is going away for good; the thread goes with it, after what is posted already. */
    fun close() {
        stop()
        val _ = thread.quitSafely()
    }

    /** A `media_control` from the Mac. Unknown commands are ignored. */
    fun control(cmd: String, action: String? = null, position: Long = -1) {
        handler.post {
            if (!store.syncMedia) return@post
            val transport = controller?.transportControls ?: return@post
            hurryUntil = SystemClock.uptimeMillis() + 2_000
            when (cmd) {
                "play" -> transport.play()
                "pause" -> transport.pause()
                "next" -> transport.skipToNext()
                "previous" -> transport.skipToPrevious()
                "seek" -> if (position >= 0) transport.seekTo(position)
                "custom" -> {
                    // Only an action the session offers now: the id comes from the Mac.
                    val id = action ?: return@post
                    if (controller?.playbackState?.customActions.orEmpty().any { it.action == id }) {
                        transport.sendCustomAction(id, null)
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------------- registration

    private fun register() {
        if (registered || !store.syncMedia) return
        val sessions = try {
            manager.addOnActiveSessionsChangedListener(sessionsListener, component, handler)
            manager.getActiveSessions(component)
        } catch (e: SecurityException) {
            val _ = runCatching { manager.removeOnActiveSessionsChangedListener(sessionsListener) }
            if (!warned) {
                warned = true
                Journal.i("cannot read media sessions, no notification access: ${e.message}")
            }
            return
        }
        registered = true
        onSessions(sessions)
    }

    private fun unregister() {
        if (!registered) return
        registered = false
        val _ = runCatching { manager.removeOnActiveSessionsChangedListener(sessionsListener) }
        letGo()
        pending?.let(handler::removeCallbacks)
        pending = null
    }

    private fun letGo() {
        controller?.let { val _ = runCatching { it.unregisterCallback(callback) } }
        others.forEach { val _ = runCatching { it.unregisterCallback(waiting) } }
        controller = null
        others = emptyList()
    }

    private fun onSessions(sessions: List<MediaController>) {
        letGo()
        // A playing session wins; otherwise the first one carrying metadata. A single paused
        // session must show up too, so the user can resume it from the Mac.
        // An app on Off or Title only shows no more of what it plays than of its notifications.
        val shown = sessions.filter { it.packageName != BuildConfig.APPLICATION_ID && store.modeFor(it.packageName) == Store.MODE_FULL }
        controller = shown.firstOrNull(::plays) ?: shown.firstOrNull { it.metadata != null }
        controller?.registerCallback(callback, handler)
        others = shown - listOfNotNull(controller)
        others.forEach { it.registerCallback(waiting, handler) }
        lastShape = null                 // a new session's first state always counts
        schedule()
    }

    // ---------------------------------------------------------------- sending

    /**
     * 100 ms coalescing: on a track change, metadata and state fire as separate callbacks. Play and
     * pause of the same track, asked for on the Mac, go out almost at once.
     */
    private fun schedule() {
        val pressed = SystemClock.uptimeMillis() < hurryUntil && lastSent?.title ==
            controller?.metadata.text(MediaMetadata.METADATA_KEY_TITLE, MediaMetadata.METADATA_KEY_DISPLAY_TITLE)
        pending?.let(handler::removeCallbacks)
        val task = Runnable {
            pending = null
            if (store.syncMedia) report()
        }
        pending = task
        handler.postDelayed(task, if (pressed) PRESSED_MS else COALESCE_MS)
    }

    private fun publish(media: Protocol.Media, meta: MediaMetadata? = null) {
        val msg = media.updateAfter(lastSent) { artwork(meta) } ?: return
        if (Link.sendMedia(msg)) lastSent = media
    }

    private fun report() {
        val c = controller ?: return publish(Protocol.Media(active = false))
        val playback = c.playbackState
        val state = playback?.state ?: PlaybackState.STATE_NONE
        if (state == PlaybackState.STATE_NONE ||
            state == PlaybackState.STATE_STOPPED ||
            state == PlaybackState.STATE_ERROR
        ) {
            return publish(Protocol.Media(active = false))
        }
        val meta = c.metadata
        val title = meta.text(MediaMetadata.METADATA_KEY_TITLE, MediaMetadata.METADATA_KEY_DISPLAY_TITLE)
        val artist = meta.text(MediaMetadata.METADATA_KEY_ARTIST, MediaMetadata.METADATA_KEY_ALBUM_ARTIST)
        val album = meta.text(MediaMetadata.METADATA_KEY_ALBUM)
        val media = Protocol.Media(
            active = true,
            // Between two songs a player buffers for a moment: that is not a pause.
            playing = state == PlaybackState.STATE_PLAYING || state in BETWEEN && lastSent?.playing == true,
            title = title,
            artist = artist,
            album = album,
            app = packages.appLabel(c.packageName),
            pkg = c.packageName,
            actions = customActions(c, playback),
            // A live stream has no length.
            progress = meta?.getLong(MediaMetadata.METADATA_KEY_DURATION)?.takeIf { it > 0 && playback != null && playback.position >= 0 }
                ?.let { duration -> progress(playback!!, duration) },
            cover = COVERS.any { meta?.containsKey(it) == true },
        )
        publish(media, meta)
    }

    /**
     * The player's own buttons (shuffle, repeat, like), two at most, as the lock screen shows
     * them. Their icons live in the player's package; keep the recently used ones.
     */
    private fun customActions(c: MediaController, playback: PlaybackState?): List<Protocol.MediaAction> =
        playback?.customActions.orEmpty().take(MAX_ACTIONS).map { a ->
            val icon = iconCache.getOrPut("${c.packageName}:${a.icon}") { actionIcon(c.packageName, a.icon) }
            Protocol.MediaAction(a.action, a.name?.toString().orEmpty(), icon)
        }

    private val iconCache = object : LinkedHashMap<String, String?>(32, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, String?>): Boolean = size > 32
    }

    /** A small PNG of one of the player's drawables, in base64; null when it cannot be drawn. */
    private fun actionIcon(pkg: String, res: Int): String? = runCatching {
        val drawable = packages.getResourcesForApplication(pkg).getDrawable(res, null)
        // Drawn large, then cut to the glyph: players pad their icons (Spotify's fill a third of
        // the canvas), and the Mac would show the padding as a dot.
        val big = Bitmap.createBitmap(ACTION_DRAW_PX, ACTION_DRAW_PX, Bitmap.Config.ARGB_8888)
        Canvas(big).also { drawable.setBounds(0, 0, ACTION_DRAW_PX, ACTION_DRAW_PX); drawable.draw(it) }
        val glyph = glyphBounds(big) ?: return@runCatching null
        val side = maxOf(glyph.width(), glyph.height())
        val square = if (glyph.width() == big.width && glyph.height() == big.height) {
            big
        } else {
            val x = (side - glyph.width()) / 2
            val y = (side - glyph.height()) / 2
            Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888).also {
                Canvas(it).drawBitmap(big, glyph, android.graphics.Rect(x, y, x + glyph.width(), y + glyph.height()), null)
            }
        }
        val icon = Bitmap.createScaledBitmap(square, ACTION_ICON_PX, ACTION_ICON_PX, true)
        val bytes = ByteArrayOutputStream().use { icon.compress(Bitmap.CompressFormat.PNG, 100, it); it.toByteArray() }
        Base64.encodeToString(bytes, Base64.NO_WRAP)
    }.getOrNull()

    /** The box around the pixels that are not transparent; null for an empty drawing. */
    private fun glyphBounds(b: Bitmap): android.graphics.Rect? {
        val width = b.width
        val height = b.height
        val px = IntArray(width * height)
        b.getPixels(px, 0, width, 0, 0, width, height)
        var left = width
        var right = -1
        var top = height
        var bottom = -1
        for (y in 0 until height) {
            val row = y * width
            var x = 0
            while (x < width && px[row + x] ushr 24 <= 8) x++
            if (x == width) continue
            if (top == height) top = y
            bottom = y
            left = minOf(left, x)
            // Only the first and last visible pixels can extend a row's bounds.
            x = width - 1
            while (x > right && px[row + x] ushr 24 <= 8) x--
            right = x
        }
        return if (right < 0) null else android.graphics.Rect(left, top, right + 1, bottom + 1)
    }

    /** The track's cover as a JPEG; null when there is none or it will not fit. */
    private fun artwork(meta: MediaMetadata?): ByteArray? {
        val source = COVERS.firstNotNullOfOrNull { key -> runCatching { meta?.getBitmap(key) }.getOrNull() } ?: return null
        return runCatching {
            if (source.isRecycled) return null
            val soft = if (source.config == Bitmap.Config.HARDWARE) source.copy(Bitmap.Config.ARGB_8888, false) else source
            val (w, h) = NotificationImage.fit(soft.width, soft.height, ART_EDGE)
            val scaled = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(scaled)
            // One filtered draw for opaque sRGB. RGB_565 needs the intermediate rounding,
            // and drawing into a destination rectangle ignores bitmap density.
            if (!soft.hasAlpha() && soft.config == Bitmap.Config.ARGB_8888 &&
                soft.colorSpace?.isSrgb == true && soft.density == scaled.density
            ) {
                canvas.drawBitmap(soft, null, android.graphics.Rect(0, 0, w, h), Paint(Paint.FILTER_BITMAP_FLAG))
            } else {
                // Keep the original density conversion and white backing for transparent covers.
                canvas.drawColor(Color.WHITE)
                canvas.drawBitmap(Bitmap.createScaledBitmap(soft, w, h, true), 0f, 0f, null)
            }
            if (soft !== source) soft.recycle()     // full size, and outside the Java heap: not left to the collector
            NotificationImage.encode(false, Link.pictureLimit, png = {}, jpeg = { quality, out -> scaled.compress(Bitmap.CompressFormat.JPEG, quality, out) })
        }.getOrNull()
    }

    /** Returns the first non-empty key; an empty string when none of them is set. */
    private fun MediaMetadata?.text(vararg keys: String): String =
        keys.firstNotNullOfOrNull { this?.getString(it)?.takeIf(String::isNotEmpty) }.orEmpty()

    /** The "Media" toggle or an app's tier moved. Off: tell the Mac there is nothing and stop listening. */
    private fun applySetting() {
        if (store.syncMedia) {
            // Again even so: Android has dropped the listener if notification access was off meanwhile.
            unregister()
            register()
        } else if (registered) {
            unregister()
            publish(Protocol.Media(active = false))
        }
    }

    companion object {
        private val COVERS = listOf(
            MediaMetadata.METADATA_KEY_ART, MediaMetadata.METADATA_KEY_ALBUM_ART, MediaMetadata.METADATA_KEY_DISPLAY_ICON,
        )
        private const val COALESCE_MS = 100L
        private const val PRESSED_MS = 40L
        private val BETWEEN = setOf(
            PlaybackState.STATE_BUFFERING, PlaybackState.STATE_CONNECTING, PlaybackState.STATE_SKIPPING_TO_NEXT,
            PlaybackState.STATE_SKIPPING_TO_PREVIOUS, PlaybackState.STATE_SKIPPING_TO_QUEUE_ITEM,
        )
        /** What the Mac takes at most: sharp in the window's player and in macOS's own card. */
        private const val ART_EDGE = 1024
        private const val MAX_ACTIONS = 2
        /** A 16 pt glyph on a 2x screen, with room to spare. */
        private const val ACTION_ICON_PX = 48
        private const val ACTION_DRAW_PX = 144

        /** The settings screen has no handle on the link; this is how it finds the live bridge. */
        @Volatile
        private var active: MediaBridge? = null

        /** The position as of now: a playing session reports it once and lets the reader count on. */
        private fun progress(state: PlaybackState, duration: Long): Protocol.Media.Progress {
            val now = SystemClock.elapsedRealtime()
            val playing = state.state == PlaybackState.STATE_PLAYING && state.lastPositionUpdateTime > 0
            val since = if (playing) ((now - state.lastPositionUpdateTime) * state.playbackSpeed).toLong() else 0
            return Protocol.Media.Progress(
                position = (state.position + since).coerceIn(0, duration), duration = duration,
                speed = state.playbackSpeed.takeIf { it > 0 } ?: 1f,
                seekable = state.actions and PlaybackState.ACTION_SEEK_TO != 0L, at = now,
            )
        }

        fun settingChanged() {
            val bridge = active ?: return
            bridge.handler.post { bridge.applySetting() }
        }
    }
}
