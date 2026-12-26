// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import android.os.SystemClock
import android.util.Log
import dev.andromac.feature.ClipboardBridge
import dev.andromac.feature.FileTransfer
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import org.json.JSONObject

/**
 * The single in-process link state. The NotificationListenerService, the QS tile and the
 * activities are not separate process components; they all talk through here, so no IPC.
 */
object Link {

    sealed interface State {
        data object Stopped : State
        data object Searching : State
        data class Connected(val peerName: String, val macBattery: Protocol.MacBattery? = null) : State
        data class NeedsPairing(val peerKey: ByteArray, val peerName: String, val sas: String, val hybrid: Boolean, val shape: Protocol.MacShape = Protocol.MacShape.NOTCH) : State
        data class KeyChanged(val peerName: String, val sas: String) : State
    }

    @Volatile private var session: Session? = null

    @Volatile
    var state: State = State.Stopped
        private set

    /**
     * Live diagnostic for the setup guide: was the Mac seen during the last scan?
     *
     * Telling the user "cannot connect" does not help; telling them which step is stuck does.
     * If the mDNS scan finds the Mac, the problem is pairing rather than the network; if it
     * does not, either the network is wrong or the Mac app is not running.
     */
    @Volatile
    var macSeenOnNetwork: Boolean = false
        internal set

    /** The link up now came through [dev.andromac.net.Remote]. */
    @Volatile
    var isRemote: Boolean = false
        internal set

    /** The AndroMac version the connected Mac runs, from its hello; null before one, or from an old Mac. */
    @Volatile
    var macVersion: Version? = null

    /** The connected Mac takes volume and trackpad commands; an older one does not. Null before its first hello. */
    @Volatile
    var macControllable: Boolean? = null
        internal set(value) {
            if (value == field) return
            field = value
            // The hello that says so comes after the link is already shown as connected.
            listeners.forEach { val _ = runCatching { it(state) } }
        }

    /** The connection loop waits a while for its next try, or for a network: nothing is being dialled. */
    @Volatile
    var waiting = false
        internal set(value) {
            if (value == field) return
            field = value
            listeners.forEach { val _ = runCatching { it(state) } }
        }

    /** Who shows what the Mac plays, and whether only that and not how loud. It reports either only while someone does. */
    private val macWatchers = mutableMapOf<Any, Boolean>()

    /** Each new link needs its own call: the Mac forgets who asked when one ends. */
    fun watchMac(watcher: Any, on: Boolean, songOnly: Boolean = false) {
        // Null for nobody, false once somebody wants all of it.
        val (before, now) = synchronized(macWatchers) {
            val before = macWatchers.values.minOrNull()
            if (on) macWatchers[watcher] = songOnly else macWatchers.remove(watcher)
            before to macWatchers.values.minOrNull()
        }
        if (before == false && now != false) macSystem?.let { lastSystem = it }
        // The song alone is no answer for a screen that shows the volume too.
        if (now == null || before == true && now == false) macSystem = null
        if (now != before || on && now == songOnly) send(Protocol.macControl("watch").put("on", now != null).put("song", now == true))
    }

    /** The Mac's sound and what it allows, while such a screen is open; null before it answered. */
    @Volatile
    var macSystem: Protocol.MacSystem? = null
        internal set(value) {
            field = value
            if (value != null) macSong = value.song
            listeners.forEach { val _ = runCatching { it(state) } }
        }

    /** The last whole report over this link: a screen that opens again starts from it instead of from nothing. */
    @Volatile
    var lastSystem: Protocol.MacSystem? = null
        private set

    /** How large a picture this Mac takes; less from away, where it may go over mobile data. */
    val pictureLimit: Int get() = when {
        (macVersion?.major ?: 0) < 2 -> NotificationImage.OLD_MAX_BYTES
        isRemote -> NotificationImage.MAX_BYTES / 4
        else -> NotificationImage.MAX_BYTES
    }

    /** The song whose cover came last: it stays for as long as it is that song. */
    private var covered: Protocol.MacTrack? = null

    internal fun heardSystem(now: Protocol.MacSystem) {
        val track = now.track
        if (track?.art != null) covered = track
        val art = covered?.takeIf { track != null && it.sameSong(track) }?.art
        macSystem = if (track == null || track.art === art) now else now.copy(track = track.copy(art = art))
    }

    /** What this Mac played when last told: it stays while the screen is off and nobody asks. */
    @Volatile
    var macSong: Protocol.MacSong? = null
        private set

    @Volatile
    var discoveredMacs: Map<String, String> = emptyMap()
        private set

    /** NSD callbacks can arrive on several threads; the read-modify-write is serialized here. */
    internal fun setDiscovered(update: (Map<String, String>) -> Map<String, String>) {
        val changed = synchronized(this) {
            val next = update(discoveredMacs)
            (next != discoveredMacs).also { discoveredMacs = next }
        }
        if (changed) listeners.forEach { val _ = runCatching { it(state) } }
    }

    /**
     * The link stays down until someone connects: after Disconnect, here or on the Mac, or with auto-connect
     * off. In memory only, so a restart of the phone or of the app ends it too.
     */
    @Volatile var resting = false
        private set

    internal fun rest() { resting = true }
    internal fun endRest() { resting = false }

    private val listeners = CopyOnWriteArrayList<(State) -> Unit>()

    fun addListener(l: (State) -> Unit) { listeners += l; l(state) }
    fun removeListener(l: (State) -> Unit) { listeners -= l }

    /**
     * The same state twice is one event. The connection loop re-enters Searching on every
     * attempt, and each redundant event re-rendered the main screen, which read as a flicker.
     */
    internal fun setState(s: State) {
        if (s == state) return
        state = s
        refresh()
    }

    /** The same news again, for those who also read a switch that has just changed. */
    internal fun refresh() = listeners.forEach { val _ = runCatching { it(state) } }

    /**
     * Publishes [s] with [hello] already first in the send queue: nothing another thread sends can
     * go out ahead of it, and a Mac that has this phone's auto-connect off reads the hello first to
     * decide whether to let it in (PROTOCOL §3). Null when it has been sent already.
     */
    internal fun attach(s: Session, hello: JSONObject?) {
        if (hello != null) io.execute { write(s) { it.send(hello) } }
        session = s
        // A copy the dead link swallowed goes again, first thing on the new one: only to the Mac it
        // was meant for, and only while it is still the latest thing the user copied.
        unconfirmed?.let { (key, msg, at) ->
            unconfirmed = null
            if (key.contentEquals(s.peerStaticPub) && SystemClock.elapsedRealtime() - at < RESEND_MS) sendConfirmed(s, msg)
            else ClipboardBridge.notArrived()
        }
    }
    internal fun detach() {
        session = null
        macSong = null
        lastSystem = null
    }

    val isConnected: Boolean get() = session != null

    /** Something that has just gone over the link. Only the home screen follows it, while it is open ([onMoved]). */
    class Moved(val kind: Kind, val toMac: Boolean) {
        enum class Kind { NOTIFICATION, CLIPBOARD, FILE }
    }

    @Volatile var onMoved: ((Moved) -> Unit)? = null

    fun moved(kind: Moved.Kind, toMac: Boolean) { onMoved?.invoke(Moved(kind, toMac)) }

    /** The proven key of the Mac on the other end; null without a link. */
    val macKey: ByteArray? get() = session?.peerStaticPub

    /**
     * Most callers run on the main thread (NotificationListenerService, BroadcastReceiver,
     * activities). A socket write there throws `NetworkOnMainThreadException`, so sending is
     * handed to one background thread — being single-threaded also preserves ordering.
     */
    private val io = Executors.newSingleThreadExecutor { r ->
        Thread(r, "andromac-send").apply { isDaemon = true }
    }

    /** Holds the fallback close of [hangUp]. */
    private val timer by lazy {
        Executors.newSingleThreadScheduledExecutor { r -> Thread(r, "andromac-hangup").apply { isDaemon = true } }
    }

    /**
     * Send [last] and then hang up, in that order; false with no link. A write stuck on a Mac that
     * stopped reading would hold the close back for the whole read timeout, and the close is what
     * frees such a write ([Session.close]), so it also comes on its own after [HANG_UP_GRACE_MS].
     */
    fun hangUp(last: JSONObject): Boolean {
        val s = session ?: return false
        io.execute {
            val _ = runCatching { s.send(last) }
            s.close()
        }
        timer.schedule({ s.close() }, HANG_UP_GRACE_MS, TimeUnit.MILLISECONDS)
        return true
    }

    /** True if the message was queued. With no link it is dropped silently (PROTOCOL §6 — nothing is buffered). */
    fun send(msg: JSONObject): Boolean = enqueue { it.send(msg) }

    /** [send], but only to the Mac with this key: the link may have moved to another one meanwhile. */
    internal fun sendTo(mac: ByteArray, msg: JSONObject): Boolean =
        enqueue(session?.takeIf { it.peerStaticPub.contentEquals(mac) }) { it.send(msg) }

    internal fun sendMedia(msg: Protocol.MediaUpdate): Boolean = enqueue { it.sendJson(msg.json()) }

    internal fun sendNotification(msg: Protocol.Notification): Boolean = enqueue { it.sendJson(msg.json()) }

    internal fun sendAppIcon(pkg: String, png: ByteArray): Boolean = enqueue { it.sendJson(Protocol.appIcon(pkg, png)) }

    internal fun sendFileChunk(json: ByteArray): Boolean = enqueue { it.sendJson(json) }

    // Store replaces these snapshots on edits. Encode on the sender once the session check passes.
    internal fun sendAppModes(apps: List<Protocol.AppLabel>, modes: Map<String, Int>): Boolean =
        enqueue { it.sendJson(Protocol.appModes(apps, modes, Store.MODE_FULL)) }

    private inline fun enqueue(target: Session? = session, crossinline send: (Session) -> Unit): Boolean {
        val s = target ?: return false
        io.execute {
            if (session !== s) return@execute        // drop it if the link changed in the meantime
            write(s, send)
        }
        return true
    }

    @Volatile private var lastHeardAt = 0L
    /** The last copy sent and not yet followed by a pong: the Mac's key, the copy, when. */
    @Volatile private var unconfirmed: Triple<ByteArray, Protocol.Clipboard, Long>? = null

    /**
     * A copy the user just made, which must reach the Mac. A Mac that went away without closing
     * the socket (sleep, a restart, Wi-Fi roaming) leaves it looking open here: writes are taken
     * and never answered, and the phone noticed only at the 300 s read timeout, so copies made in
     * between were lost until the panel was opened. A ping follows the copy; when nothing at all
     * comes back in [PROBE_MS] the link is closed, the service reconnects, and [attach] sends the
     * copy again.
     */
    fun sendConfirmed(msg: Protocol.Clipboard): Boolean {
        val s = session ?: return false
        sendConfirmed(s, msg)
        return true
    }

    private fun sendConfirmed(s: Session, msg: Protocol.Clipboard) {
        val sentAt = SystemClock.elapsedRealtime()
        unconfirmed = Triple(s.peerStaticPub, msg, sentAt)
        probe(s, sentAt, "a copy", msg)
    }

    /**
     * The Mac knocked while this side still holds a session: the Mac knocks only phones it has
     * no session with, so the link is probably dead (a restart whose FIN never arrived). A knock
     * proves nothing, so it does not drop the link by itself: silence after a ping does.
     */
    fun probeLink() {
        val s = session ?: return
        probe(s, SystemClock.elapsedRealtime(), "a knock")
    }

    /** After a notification, as after a copy: a dead link would swallow it for minutes. One question at a time. */
    fun askArrived() {
        val s = session ?: return
        if (asking === s) return
        asking = s
        probe(s, SystemClock.elapsedRealtime(), "a notification")
    }
    @Volatile private var asking: Session? = null

    private fun probe(s: Session, sentAt: Long, after: String, copy: Protocol.Clipboard? = null) {
        // Keep the copy and its ping together on the session that owns the retry.
        enqueue(s) {
            if (copy != null) it.sendJson(copy.json())
            it.send(Protocol.ping())
        }
        timer.schedule({
            if (session === s && lastHeardAt < sentAt) {
                Log.i(TAG, "silence after $after, the link is half-open; reconnecting")
                s.close()
            }
        }, if (FileTransfer.busy) BUSY_PROBE_MS else PROBE_MS, TimeUnit.MILLISECONDS)
    }

    /**
     * Any message proves the link is alive, not only the pong: that one can sit behind megabytes of
     * file chunks, whose acks keep coming.
     */
    fun heard() { lastHeardAt = SystemClock.elapsedRealtime() }

    /** The Mac answered: everything sent before the ping arrived. */
    fun pongReceived() {
        unconfirmed = null
        asking = null
    }

    private inline fun write(s: Session, send: (Session) -> Unit) {
        try {
            send(s)
        } catch (e: Exception) {
            Log.w(TAG, "send failed, dropping the link", e)
            s.close()
        }
    }

    private const val HANG_UP_GRACE_MS = 1_000L
    /** A Mac on the same Wi-Fi answers in milliseconds; a phone waking its radio, well under this. */
    private const val PROBE_MS = 4_000L
    /** With a file on its way the question waits behind what is already queued. The Mac waits as long. */
    private const val BUSY_PROBE_MS = 20_000L
    /** A copy older than this is not sent again after a reconnect (CopyWatcher uses the same window). */
    private const val RESEND_MS = 60_000L
    const val TAG = "AndroMac"
}
