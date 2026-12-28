// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationManager
import android.app.Person
import android.app.RemoteInput
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Icon
import android.media.AudioManager
import android.media.AudioPlaybackConfiguration
import android.media.session.MediaSessionManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.HandlerThread
import android.os.Parcelable
import android.os.SystemClock
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import android.view.KeyEvent
import dev.andromac.core.Conversation
import dev.andromac.core.Link
import dev.andromac.core.LiveActivity
import dev.andromac.core.NotificationImage
import dev.andromac.core.Protocol
import dev.andromac.core.Store
import dev.andromac.net.LinkService
import java.nio.ByteBuffer
import java.util.concurrent.ConcurrentHashMap

/**
 * The notification mirror. Fully event-driven — no polling (PROTOCOL §6.3).
 * The system already wakes this service when a notification arrives, so the extra battery
 * cost is close to zero.
 *
 * Everything past the system callbacks runs on one relay thread ([handler]): reading a picture
 * can touch a content provider and decode an image, which does not belong on the main thread.
 */
class NotificationRelay : NotificationListenerService() {

    private lateinit var store: Store
    /** When each app last posted. */
    private val heard = ConcurrentHashMap<String, Long>()
    private val power by lazy { getSystemService(android.os.PowerManager::class.java) }
    private val keyguard: KeyguardManager by lazy { getSystemService(KeyguardManager::class.java) }

    override fun onCreate() {
        super.onCreate()
        store = Store(this)
    }

    override fun onListenerConnected() {
        instance = this
        LinkService.startIfPaired(this)
        pushExisting()
        if (Build.MANUFACTURER.equals("samsung", ignoreCase = true)) audio.registerAudioPlaybackCallback(alarmSound, handler)
        MediaBridge.settingChanged()      // this access opens the media sessions too, also on a live link
        LauncherApps.allowed(this)
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        audio.unregisterAudioPlaybackCallback(alarmSound)
        worker.quitSafely()
        super.onDestroy()
    }

    private val audio by lazy { getSystemService(AudioManager::class.java) }

    /** One UI's clock posts before it sounds, and only the sound says that it rings ([LiveActivity.rings]). */
    private val alarmSound = object : AudioManager.AudioPlaybackCallback() {
        private var on = false
        override fun onPlaybackConfigChanged(configs: List<AudioPlaybackConfiguration>) {
            val now = LiveActivities.alarmSounds(configs)
            if (now != on) { on = now; refreshLive() }
        }
    }

    override fun onListenerDisconnected() {
        if (instance === this) instance = null
        // After an app update, or after an OEM kills the service, the system does not rebind
        // on its own; without asking for it the mirror silently stops working.
        val _ = runCatching { requestRebind(ComponentName(this, NotificationRelay::class.java)) }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (!store.syncNotifications && !store.syncLive) return
        heard[sbn.packageName] = sbn.postTime
        stayAwake(sbn)
        handler.post {
            if (isLive(sbn)) {
                scheduleLive(sbn)
                if (sbn.notification.category == Notification.CATEGORY_CALL) ring(sbn) else if (store.syncLive) {
                    // It may have begun as an ordinary one ("Order received"). The Mac clears that one itself,
                    // if it shows live activities of this app; the next ordinary one is new to it either way (no tier is -1).
                    cancelPending(sbn.key)
                    lastSent.computeIfPresent(sbn.key) { _, sent -> sent.copy(mode = -1) }
                }
            } else {
                endLive(sbn.key)             // a finished download turns into an ordinary notification
                schedule(sbn)
            }
            letSleep()
        }
    }

    /** A ringing call is an alert too, until somebody picks up here or there. */
    private fun ring(sbn: StatusBarNotification) {
        if (isRinging(sbn)) schedule(sbn) else takeBack(sbn.key)
    }

    /**
     * No removal for a notification that was never sent (app turned off, silent, lock filter): the
     * Mac has no counterpart for it and it would wake the radio for nothing.
     */
    private fun takeBack(key: String) {
        cancelPending(key)
        // Without a link it stays listed, and the Mac hears of it once it is back ([pushExisting]).
        if (key in lastSent && Link.send(Protocol.notificationRemove(key))) lastSent.remove(key)
    }

    private fun isRinging(sbn: StatusBarNotification) =
        LiveActivities.call(this, sbn.notification) == LiveActivity.Call.RINGING

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        if (!store.syncNotifications && !store.syncLive) return
        handler.post {
            endLive(sbn.key)
            sentImages.forget(sbn.key)
            postedAt.remove(sbn.key)
            missed.remove(sbn.key)
            takeBack(sbn.key)
            letSleep()
        }
    }

    /**
     * Delays the send by [FIRST_MS], and by [COALESCE_MS] while an app updates one notification
     * several times per second (download percentage, typing indicator); repeats that land inside
     * this window collapse into a single send, and ones removed inside it are never sent. Saves
     * both noise and radio time. A repeat pushes back only the longer wait: an app that posts a
     * message two or three times at once does not hold it up.
     */
    private fun schedule(sbn: StatusBarNotification) {
        if (!store.syncNotifications) return
        val now = SystemClock.elapsedRealtime()
        val before = postedAt.put(sbn.key, now)
        pending[sbn.key]?.takeIf { it.first }?.let { it.newest = sbn; return }
        val repeated = before != null && now - before < COALESCE_MS
        cancelPending(sbn.key)
        val task = Due(sbn, first = !repeated)
        pending[sbn.key] = task
        handler.postDelayed(task, if (repeated) COALESCE_MS else FIRST_MS)
    }

    private inner class Due(var newest: StatusBarNotification, val first: Boolean) : Runnable {
        override fun run() {
            pending.remove(newest.key)
            send(newest)
            letSleep()
        }
    }

    /**
     * With the screen off the phone may go back to sleep as soon as an app has posted, and the
     * waiting notification then left with whatever woke it next. Taken before the hop to the relay
     * thread, let go once the Mac has answered ([letSleep]) and at the latest after [AWAKE_MS].
     */
    private fun stayAwake(sbn: StatusBarNotification) {
        if (power.isInteractive || !Link.isConnected || !store.syncNotifications) return
        if (!isRelayable(sbn) || store.modeFor(sbn.packageName) == Store.MODE_OFF) return
        if (!store.syncSilentNotifications && importanceOf(sbn) < NotificationManager.IMPORTANCE_DEFAULT) return   // send() drops it
        awake.acquire(AWAKE_MS)
    }

    private fun letSleep() {
        if (pending.isEmpty() && !asked) awake.release()
    }

    private val awake by lazy {
        power.newWakeLock(android.os.PowerManager.PARTIAL_WAKE_LOCK, "AndroMac:notification").apply { setReferenceCounted(false) }
    }

    private fun cancelPending(key: String) {
        pending.remove(key)?.let(handler::removeCallbacks)
    }

    /** [replay] is one that was already up when the link came. It arrives silently, unless the Mac [missed] it. */
    private fun send(sbn: StatusBarNotification, replay: Boolean = false) {
        if (!isRelayable(sbn)) return

        // Record the app BEFORE the silence filter. Otherwise an app that only ever posts
        // silent notifications would never appear on the filter screen and the user could not
        // find it to turn it on. Structural noise (group summaries, ongoing) is still not listed.
        val label = packageManager.appLabel(sbn.packageName)
        store.recordApp(sbn.packageName, label)

        // Earliest point that still records the app: nothing below this line can produce a
        // message, so with no Mac present a notification costs only the two lines above.
        val now = SystemClock.elapsedRealtime()
        if (!Link.isConnected) {
            missed[sbn.key] = now
            return
        }

        val mode = store.modeFor(sbn.packageName)
        if (mode == Store.MODE_OFF) return
        // One the Mac already shows and that was turned silent since is still sent on a reconnect:
        // without it the Mac takes the notification for gone and drops its buttons.
        if (!store.syncSilentNotifications &&
            importanceOf(sbn) < NotificationManager.IMPORTANCE_DEFAULT &&
            !(replay && isShown(sbn.key))
        ) {
            return
        }

        // "Only when locked": there is no point seeing the same notification again on the Mac
        // while looking at the phone, and with the screen off nobody is, locked already or not.
        // One the Mac already shows goes again on a reconnect, for the same reason as above.
        val inUse = power.isInteractive && !keyguard.isKeyguardLocked
        if (store.onlyWhenLocked && inUse && !(replay && isShown(sbn.key))) return

        val n = sbn.notification
        val extras = n.extras
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()
        if (title.isEmpty() && text.isEmpty()) return

        val actions = n.actions.orEmpty().map {
            val name = it.title?.toString().orEmpty()
            Protocol.Action(
                title = name,
                reply = it.remoteInputs?.isNotEmpty() == true,
                deletes = it.semanticAction == Notification.Action.SEMANTIC_ACTION_DELETE ||
                    name.equals(systemDelete(), ignoreCase = true),
            )
        }

        // Full tier only, and only when it differs from what the Mac already has (ENERGY rule 26).
        val image = if (mode == Store.MODE_FULL) quietly { newPicture(sbn) } else null

        // The same content posted again (apps re-post to bump a timestamp, a progress tick that
        // did not change the text, a "seen" state): the Mac already shows exactly this, so the
        // radio is not woken for it. Only the reconnect push sends it again, silently. A picture
        // that arrived late (a contact photo loaded after the first post) goes out, silently.
        val startsAt = LiveActivities.startsAt(this, sbn, title, text)
        val earlier = quietly { Conversation.earlier(messages(extras), text) }.orEmpty()
        val signature = Content(mode, title, text, actions, startsAt, earlier)
        val before = lastSent.put(sbn.key, signature)
        val unchanged = before == signature
        // Only its time has passed ("Meeting", once it has begun): the Mac is told, but it does not alert again.
        val sameWords = before != null && before.copy(startsAt = startsAt) == signature
        if (unchanged && !replay && image == null) return
        val late = replay && missed[sbn.key]?.let { now - it < MISSED_MS } == true

        // TITLE_ONLY: the content NEVER LEAVES the phone. The redaction happens here, not on the Mac.
        val redacted = mode == Store.MODE_TITLE_ONLY

        val sent = Link.sendNotification(
            Protocol.notification(
                id = sbn.key,
                app = label,
                pkg = sbn.packageName,
                title = if (redacted) "" else title,
                text = if (redacted) "" else text,
                silent = !late && (replay || sameWords) ||
                    importanceOf(sbn) < NotificationManager.IMPORTANCE_DEFAULT,
                redacted = redacted,
                actions = if (redacted) emptyList() else actions,
                image = image,
                phoneInUse = inUse,
                call = n.category == Notification.CATEGORY_CALL,
                startsIn = startsAt?.takeUnless { redacted }?.let { it - System.currentTimeMillis() },
                earlier = earlier,
            )
        )
        if (sent && !replay) Link.moved(Link.Moved.Kind.NOTIFICATION, toMac = true)
        if (replay && !late) return
        missed[sbn.key] = now
        asked = true
        Link.askArrived()
    }

    /** Android's own word for "Delete" in the phone's language: not every app says what its button means. */
    private fun systemDelete(): String? = deleteId.takeIf { it != 0 }?.let(Resources.getSystem()::getString)

    @get:SuppressLint("DiscouragedApi")   // the text has no public constant
    private val deleteId by lazy { Resources.getSystem().getIdentifier("delete", "string", "android") }

    // --- live activities (PROTOCOL §5 `live`) ---

    /**
     * Unlike [schedule], an update never pushes the send back: a download that redraws ten times a
     * second would then never be sent. The newest post is the one read when the wait is over.
     */
    private fun scheduleLive(sbn: StatusBarNotification) {
        if (!store.syncLive) return
        val shape = LiveActivities.shape(sbn.notification)
        if (liveShapes.put(sbn.key, shape).let { it != null && it != shape }) {
            hurryLive(sbn.key)
            liveShapes[sbn.key] = shape     // it has put the waiting one's, which is older
        }
        liveWaiting[sbn.key]?.let { it.newest = sbn; return }
        val waiting = Waiting(sbn).also { liveWaiting[sbn.key] = it }
        val wait = LiveActivity.wait(live[sbn.key]?.second, SystemClock.elapsedRealtime())
        // Only while it is still the one waiting: [endLive] may have dropped it and a new one begun.
        handler.postDelayed({ if (liveWaiting.remove(sbn.key, waiting)) sendLive(waiting.newest) }, wait)
    }

    /** A person did something, here or on the Mac: what it changes goes out at once, not after [LiveActivity.MIN_GAP_MS]. */
    private fun hurryLive(key: String) {
        live.computeIfPresent(key) { _, (activity, _) -> activity to 0L }
        liveWaiting.remove(key)?.let { scheduleLive(it.newest) }
    }

    private fun isLive(sbn: StatusBarNotification) = sbn.packageName != packageName && LiveActivities.isLive(this, sbn)

    private fun sendLive(sbn: StatusBarNotification) {
        val mode = store.modeFor(sbn.packageName)
        if (!store.syncLive || mode == Store.MODE_OFF) return endLive(sbn.key)
        val label = packageManager.appLabel(sbn.packageName)
        store.recordApp(sbn.packageName, label)      // so the app can be switched off
        if (!Link.isConnected) return
        val activity = LiveActivities.read(this, sbn, label, full = mode == Store.MODE_FULL) ?: return endLive(sbn.key)
        if (activity.same(live[sbn.key]?.first)) return
        live[sbn.key] = activity to SystemClock.elapsedRealtime()
        Link.send(activity.json(System.currentTimeMillis()))
    }

    private fun endLive(key: String) {
        liveWaiting.remove(key)
        liveShapes.remove(key)
        if (live.remove(key) != null) Link.send(Protocol.liveRemove(key))
    }

    /** What is under way now, after a switch or an app's tier changed. */
    private fun refreshLive(posted: Array<out StatusBarNotification> = posted()) {
        val now = posted.filter(::isLive)
        (live.keys - now.map { it.key }.toSet()).forEach(::endLive)
        now.forEach(::sendLive)
    }

    // --- the notification's picture (PROTOCOL §5 `img`) ---

    /** The picture to send with this post, or null when there is none or the Mac already has it. */
    private fun newPicture(sbn: StatusBarNotification): Protocol.Image? {
        val (bitmap, kind) = extractPicture(sbn.notification) ?: return null
        val pixels = ByteBuffer.allocate(bitmap.byteCount).also(bitmap::copyPixelsToBuffer).array()
        // Recorded before encoding: a picture too big to send is not re-encoded on every update.
        if (!sentImages.isNew(sbn.key, NotificationImage.fingerprint(kind, bitmap.width, pixels))) return null
        val flat by lazy { bitmap.onWhite() }
        val bytes = NotificationImage.encode(
            bitmap.hasAlpha(), Link.pictureLimit,
            png = { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) },
            jpeg = { quality, out -> flat.compress(Bitmap.CompressFormat.JPEG, quality, out) },
        ) ?: return null
        return Protocol.Image(bytes, kind)
    }

    /**
     * BigPictureStyle, else the photo in the last MessagingStyle message, else the large icon as
     * an avatar. Scaled already. Each source fails quietly on its own and the next one is tried.
     */
    private fun extractPicture(n: Notification): Pair<Bitmap, String>? {
        val extras = n.extras
        val picture = quietly { extras.parcel<Bitmap>(Notification.EXTRA_PICTURE)?.let { scaled(it, PICTURE_EDGE) } }
            ?: quietly {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    extras.parcel<Icon>(Notification.EXTRA_PICTURE_ICON)?.let { render(it, PICTURE_EDGE) }
                } else null
            }
            ?: quietly { lastMessagePhoto(extras) }
        if (picture != null) return picture to NotificationImage.PICTURE
        // getLargeIcon also covers a large icon set as a Bitmap (EXTRA_LARGE_ICON).
        val avatar = quietly { n.getLargeIcon()?.let { render(it, AVATAR_EDGE) } }
        return avatar?.let { it to NotificationImage.AVATAR }
    }

    /** Every message a chat's notification carries. The user's own come without a sender, or with the user as one. */
    @Suppress("DEPRECATION")
    private fun messages(extras: Bundle): List<Conversation.Message> {
        val user = extras.parcel<Person>(Notification.EXTRA_MESSAGING_PERSON)?.name?.toString()
        return extras.getParcelableArray(Notification.EXTRA_MESSAGES).orEmpty().filterIsInstance<Bundle>().map {
            val sender = it.getCharSequence("sender")?.toString() ?: it.parcel<Person>("sender_person")?.name?.toString()
            Conversation.Message(sender?.takeIf { name -> name != user }, it.getCharSequence("text")?.toString().orEmpty())
        }
    }

    /** A chat photo is a content URI; most apps grant the listener no access, and then there is none. */
    private fun lastMessagePhoto(extras: Bundle): Bitmap? {
        @Suppress("DEPRECATION")
        val last = extras.getParcelableArray(Notification.EXTRA_MESSAGES)?.lastOrNull() as? Bundle ?: return null
        if (last.getString("type")?.startsWith("image/") != true) return null
        val uri = last.parcel<Uri>("uri") ?: return null
        return ImageDecoder.decodeBitmap(ImageDecoder.createSource(contentResolver, uri)) { decoder, info, _ ->
            val (w, h) = NotificationImage.fit(info.size.width, info.size.height, PICTURE_EDGE)
            decoder.setTargetSize(w, h)
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE      // pixels are read back below
        }
    }

    private fun render(icon: Icon, edge: Int): Bitmap? {
        val drawable = icon.loadDrawable(this) ?: return null
        (drawable as? BitmapDrawable)?.bitmap?.let { return scaled(it, edge) }
        val (w, h) = NotificationImage.fit(
            drawable.intrinsicWidth.takeIf { it > 0 } ?: edge,
            drawable.intrinsicHeight.takeIf { it > 0 } ?: edge,
            edge,
        )
        return Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888).also {
            drawable.setBounds(0, 0, w, h)
            drawable.draw(Canvas(it))
        }
    }

    private fun scaled(source: Bitmap, edge: Int): Bitmap? {
        if (source.isRecycled) return null
        val soft = if (source.config == Bitmap.Config.HARDWARE) source.copy(Bitmap.Config.ARGB_8888, false) else source
        val (w, h) = NotificationImage.fit(soft.width, soft.height, edge)
        if (w == soft.width && h == soft.height) return soft
        // A full-size copy is tens of MB outside the Java heap, where the collector does not see the need to hurry.
        return Bitmap.createScaledBitmap(soft, w, h, true).also { if (soft !== source) soft.recycle() }
    }

    /** JPEG has no alpha: transparent pixels would turn black. */
    private fun Bitmap.onWhite(): Bitmap {
        if (!hasAlpha()) return this
        return Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also {
            Canvas(it).apply { drawColor(Color.WHITE); drawBitmap(this@onWhite, 0f, 0f, null) }
        }
    }

    // The typed getParcelable(key, Class) is unreliable on API 33, so the untyped one is used.
    @Suppress("DEPRECATION")
    private inline fun <reified T : Parcelable> Bundle.parcel(key: String): T? = getParcelable<Parcelable>(key) as? T

    private inline fun <T> quietly(block: () -> T?): T? = try {
        block()
    } catch (e: Exception) {
        Log.i(Link.TAG, "notification picture skipped (${e.javaClass.simpleName})")
        null
    }

    /** Structural filter: this notification is never mirrored under any setting. */
    private fun isRelayable(sbn: StatusBarNotification): Boolean {
        // Our own notifications stay here — except the test one, whose entire purpose is to travel
        // this path and prove the listener works (SystemBridge).
        if (sbn.packageName == packageName && sbn.notification.channelId != SystemBridge.CHANNEL_TEST) {
            return false
        }
        // A call that rings is marked as ongoing and often as this phone's own.
        if (isRinging(sbn)) return true
        val flags = sbn.notification.flags
        // FLAG_LOCAL_ONLY: an app sets it to say "do not carry this to another device".
        val noisy = Notification.FLAG_GROUP_SUMMARY or
            Notification.FLAG_ONGOING_EVENT or
            Notification.FLAG_FOREGROUND_SERVICE or
            Notification.FLAG_LOCAL_ONLY
        if (flags and noisy != 0) return false
        if (!sbn.isClearable) return false
        if (sbn.packageName in DISABLED_BY_DEFAULT) return false
        return true
    }

    /**
     * Channel importance; assume DEFAULT when it cannot be read (do not filter).
     *
     * The noise filter looks at CHANNEL IMPORTANCE, not at flags. Verified on device:
     * Samsung's "1 more notification" overflow entry arrives with `flags=0` — no flag filter
     * catches it — but its channel is IMPORTANCE_LOW. `Notification.priority` is not used:
     * it has been deprecated since API 26 and returns 0 for that notification.
     */
    private fun importanceOf(sbn: StatusBarNotification): Int {
        val ranking = Ranking()
        return if (currentRanking?.getRanking(sbn.key, ranking) == true) ranking.importance
        else NotificationManager.IMPORTANCE_DEFAULT
    }

    // Compare fields directly. Joining them copies each post and conflates embedded NULs.
    private data class Content(val mode: Int, val title: String, val text: String, val actions: List<Protocol.Action>, val startsAt: Long?, val earlier: List<String>)

    private val worker = HandlerThread("notification-relay").apply { start() }
    private val handler = Handler(worker.looper)
    private val pending = HashMap<String, Due>()
    private val lastSent = HashMap<String, Content>()

    /** On the Mac as an ordinary notification: one that has turned live since is not. */
    private fun isShown(key: String) = (lastSent[key]?.mode ?: -1) >= 0
    private val sentImages = NotificationImage.Sent()
    /** What the Mac shows as under way, and when each was last sent (uptime clock). */
    private val live = HashMap<String, Pair<LiveActivity, Long>>()
    private class Waiting(var newest: StatusBarNotification)
    private val liveWaiting = HashMap<String, Waiting>()
    private val liveShapes = HashMap<String, Any>()
    /** When each notification was last posted, to tell a second message from a redraw. */
    private val postedAt = HashMap<String, Long>()
    /** Posted without a link, or sent and not answered for yet, and when. */
    private val missed = HashMap<String, Long>()
    /** The Mac was asked whether they arrived. */
    private var asked = false

    companion object {
        /** Android decides who may read one-time codes when it connects the listener, so it is connected anew. */
        fun trusted(ctx: Context) {
            val relay = instance ?: return
            relay.requestUnbind()
            // Not on its own handler, which ends with it.
            Handler(Looper.getMainLooper()).postDelayed({ requestRebind(ComponentName(ctx.applicationContext, NotificationRelay::class.java)) }, 500)
        }

        private const val COALESCE_MS = 300L
        /** Long enough for an app that posts twice at once, too short to notice. */
        private const val FIRST_MS = 60L
        /** The longest wait, the send, and the time [Link] gives the Mac to answer. */
        private const val AWAKE_MS = 5_000L
        /** One the Mac missed is news for this long. */
        private const val MISSED_MS = 60_000L
        private const val PICTURE_EDGE = NotificationImage.PICTURE_EDGE
        private const val AVATAR_EDGE = NotificationImage.AVATAR_EDGE

        /**
         * Packages that are never relayed, and so never appear on the filter screen.
         * The Google search box re-posts its notification every few minutes.
         */
        private val DISABLED_BY_DEFAULT = setOf(
            "com.google.android.googlequicksearchbox",
        )

        @Volatile
        private var instance: NotificationRelay? = null

        /** Android has it running; the access alone does not say so. */
        val isBound: Boolean get() = instance != null

        /**
         * Push the notifications currently on screen once, when the link comes up.
         * They all go out as `silent` — otherwise the Mac would get a burst of pop-ups the
         * instant it connects.
         */
        // Lint takes the relay thread for the main one: [LiveActivities] builds one detached view there.
        @SuppressLint("ThreadConstraint")
        fun pushExisting() {
            val self = instance ?: return
            if (!Link.isConnected) return
            // Called from the link thread. [lastSent], [pending] and [sentImages] must only be
            // touched from the relay thread, otherwise the HashMap corrupts under concurrent modification.
            self.handler.post {
                if (!Link.isConnected) return@post
                self.live.clear()            // the Mac dropped its own with the last session
                if (Link.macKey?.let(self.sentImages::changedMac) == true) self.lastSent.clear()
                val posted = self.posted()
                self.refreshLive(posted)
                if (!self.store.syncNotifications) return@post
                AppModeSync.push(self.store)
                self.asked = false
                posted.forEach { self.send(it, replay = true) }
                val up = posted.mapTo(HashSet()) { it.key }
                self.missed.keys.retainAll(up)
                (self.lastSent.keys - up).forEach(self::takeBack)
            }
        }

        /** The Mac has answered: what was sent before is there. */
        fun arrived() {
            val self = instance ?: return
            self.handler.post {
                self.asked = false
                self.missed.clear()
                self.letSleep()
            }
        }

        /** The apps heard from since this service started, or with a notification still up, the newest first. */
        fun heardLast(): List<String> {
            val self = instance ?: return emptyList()
            return (self.posted().map { it.packageName to it.postTime } + self.heard.map { it.key to it.value })
                .sortedByDescending { it.second }.map { it.first }.distinct()
        }

        /** A mode change coming from the Mac. */
        fun applyMode(pkg: String, mode: Int) {
            val self = instance ?: return
            if (pkg.isEmpty() || mode !in Store.MODE_OFF..Store.MODE_FULL) return
            self.store.setMode(pkg, mode)
            AppModeSync.push(self.store)
            liveChanged()
        }

        /** The live activity switch or an app's tier moved: show or take away what is under way and what plays. */
        fun liveChanged() {
            MediaBridge.settingChanged()
            val self = instance ?: return
            self.handler.post { self.refreshLive() }
        }

        /** An action trigger coming from the Mac. */
        fun runAction(key: String, index: Int, reply: String?) {
            val self = instance ?: return
            if (index >= 0) self.handler.post { self.run(key, index, reply) }
        }

        /** Dismissed on the Mac — dismiss it on the phone too. */
        fun dismiss(key: String) {
            val self = instance ?: return
            val sbn = self.find(key) ?: return
            if (self.store.modeFor(sbn.packageName) == Store.MODE_OFF) return
            val _ = runCatching { self.cancelNotification(key) }
        }
    }

    private fun run(key: String, index: Int, reply: String?) {
        // Only a notification the Mac was shown in full carried its actions there. Anything
        // else (silent, or an app on Off or Title only) the Mac never saw, so it cannot act on it either.
        if (key !in lastSent && key !in live) return
        val sbn = find(key) ?: return
        // Our own ask the person at the phone, such as whether to accept a file.
        if (sbn.packageName == packageName || store.modeFor(sbn.packageName) != Store.MODE_FULL) return
        val action = sbn.notification.actions?.getOrNull(index) ?: return
        // The app keeps this one for an unlocked phone, as Android itself would.
        if (Build.VERSION.SDK_INT >= 31 && action.isAuthenticationRequired && keyguard.isDeviceLocked) return
        try {
            val inputs = action.remoteInputs
            if (reply != null && inputs != null && inputs.isNotEmpty()) {
                val intent = Intent()
                val bundle = Bundle().apply { inputs.forEach { putCharSequence(it.resultKey, reply) } }
                RemoteInput.addResultsToIntent(inputs, intent, bundle)
                action.actionIntent.send(this, 0, intent)
            } else if (!(answersCall(sbn, index) && pickUp())) {
                action.actionIntent.send()
            }
            hurryLive(key)
        } catch (e: Exception) {
            Log.w(Link.TAG, "notification action failed", e)
        }
    }

    /**
     * Only the phone's own Answer: a button beside it, such as a text instead, must not pick the
     * call up, and another app's call is not the one the system's call service holds.
     */
    private fun answersCall(sbn: StatusBarNotification, index: Int) = Build.VERSION.SDK_INT >= 31 &&
        LiveActivities.callButton(sbn.notification, index) == Protocol.CallButton.ANSWER &&
        sbn.notification.actions[index].actionIntent.isActivity &&
        LiveActivities.cameWithPhone(this, sbn.packageName)

    /**
     * A dialer's Answer opens its own screen, which Android does not let an app do from the
     * background. The system's call service takes the button of a wired headset instead.
     */
    private fun pickUp(): Boolean {
        val calls = getSystemService(MediaSessionManager::class.java)
            .getActiveSessions(ComponentName(this, NotificationRelay::class.java))
            .firstOrNull { it.packageName == "com.android.server.telecom" } ?: return false
        return listOf(KeyEvent.ACTION_DOWN, KeyEvent.ACTION_UP)
            .all { calls.dispatchMediaButtonEvent(KeyEvent(it, KeyEvent.KEYCODE_HEADSETHOOK)) }
    }

    private fun find(key: String): StatusBarNotification? =
        runCatching { getActiveNotifications(arrayOf(key)) }.getOrNull()?.firstOrNull()

    private fun posted(): Array<out StatusBarNotification> = runCatching { activeNotifications }.getOrNull().orEmpty()
}
