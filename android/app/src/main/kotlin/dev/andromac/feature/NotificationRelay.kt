// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationManager
import android.app.RemoteInput
import android.content.ComponentName
import android.content.Intent
import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Icon
import android.media.session.MediaSessionManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.Parcelable
import android.os.SystemClock
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import android.view.KeyEvent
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
        MediaBridge.settingChanged()      // this access opens the media sessions too, also on a live link
        LauncherApps.allowed(this)
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        worker.quitSafely()
        super.onDestroy()
    }

    override fun onListenerDisconnected() {
        if (instance === this) instance = null
        // After an app update, or after an OEM kills the service, the system does not rebind
        // on its own; without asking for it the mirror silently stops working.
        val _ = runCatching { requestRebind(ComponentName(this, NotificationRelay::class.java)) }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (!store.syncNotifications && !store.syncLive) return
        handler.post {
            if (isLive(sbn)) {
                scheduleLive(sbn)
                if (sbn.notification.category == Notification.CATEGORY_CALL) ring(sbn)
            } else {
                endLive(sbn.key)             // a finished download turns into an ordinary notification
                schedule(sbn)
            }
        }
    }

    /** A ringing call is an alert too, until somebody picks up here or there. */
    private fun ring(sbn: StatusBarNotification) {
        if (isRinging(sbn)) return schedule(sbn)
        cancelPending(sbn.key)
        if (lastSent.remove(sbn.key) != null) Link.send(Protocol.notificationRemove(sbn.key))
    }

    private fun isRinging(sbn: StatusBarNotification) =
        LiveActivities.call(this, sbn.notification) == LiveActivity.Call.RINGING

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        if (!store.syncNotifications && !store.syncLive) return
        handler.post {
            endLive(sbn.key)
            cancelPending(sbn.key)
            sentImages.forget(sbn.key)
            postedAt.remove(sbn.key)
            // Do not send a removal for a notification we never sent (app turned off, silent,
            // lock filter): the Mac has no counterpart for it and it would wake the radio for nothing.
            if (lastSent.remove(sbn.key) == null) return@post
            Link.send(Protocol.notificationRemove(sbn.key))
        }
    }

    /**
     * Delays the send by [FIRST_MS], and by [COALESCE_MS] while an app updates one notification
     * several times per second (download percentage, typing indicator); repeats that land inside
     * this window collapse into a single send, and ones removed inside it are never sent. Saves
     * both noise and radio time.
     */
    private fun schedule(sbn: StatusBarNotification) {
        if (!store.syncNotifications) return
        val now = SystemClock.elapsedRealtime()
        val before = postedAt.put(sbn.key, now)
        val wait = if (before != null && now - before < COALESCE_MS) COALESCE_MS else FIRST_MS
        cancelPending(sbn.key)
        stayAwake(sbn, wait)
        val task = Runnable {
            pending.remove(sbn.key)
            send(sbn, forceSilent = false)
        }
        pending[sbn.key] = task
        handler.postDelayed(task, wait)
    }

    /**
     * With the screen off the phone may go back to sleep as soon as an app has posted, and the
     * waiting notification then left with whatever woke it next. Let go by itself, right after the send.
     */
    private fun stayAwake(sbn: StatusBarNotification, wait: Long) {
        if (power.isInteractive || !Link.isConnected || !isRelayable(sbn) || store.modeFor(sbn.packageName) == Store.MODE_OFF) return
        if (!store.syncSilentNotifications && importanceOf(sbn) < NotificationManager.IMPORTANCE_DEFAULT) return   // send() drops it
        awake.acquire(wait + SEND_MS)
    }

    private val awake by lazy {
        power.newWakeLock(android.os.PowerManager.PARTIAL_WAKE_LOCK, "AndroMac:notification").apply { setReferenceCounted(false) }
    }

    private fun cancelPending(key: String) {
        pending.remove(key)?.let(handler::removeCallbacks)
    }

    private fun send(sbn: StatusBarNotification, forceSilent: Boolean) {
        if (!isRelayable(sbn)) return

        // Record the app BEFORE the silence filter. Otherwise an app that only ever posts
        // silent notifications would never appear on the filter screen and the user could not
        // find it to turn it on. Structural noise (group summaries, ongoing) is still not listed.
        val label = packageManager.appLabel(sbn.packageName)
        store.recordApp(sbn.packageName, label)

        // Earliest point that still records the app: nothing below this line can produce a
        // message, so with no Mac present a notification costs only the two lines above.
        if (!Link.isConnected) return

        val mode = store.modeFor(sbn.packageName)
        if (mode == Store.MODE_OFF) return
        // One the Mac already shows and that was turned silent since is still sent on a reconnect:
        // without it the Mac takes the notification for gone and drops its buttons.
        if (!store.syncSilentNotifications &&
            importanceOf(sbn) < NotificationManager.IMPORTANCE_DEFAULT &&
            !(forceSilent && sbn.key in lastSent)
        ) {
            return
        }

        // "Only when locked": there is no point seeing the same notification again on the Mac
        // while looking at the phone. With the screen off, the keyguard counts as locked.
        // One the Mac already shows goes again on a reconnect, for the same reason as above.
        if (store.onlyWhenLocked && !keyguard.isKeyguardLocked && !(forceSilent && sbn.key in lastSent)) return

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
        val signature = Content(mode, title, text, actions)
        val unchanged = lastSent.put(sbn.key, signature) == signature
        if (unchanged && !forceSilent && image == null) return

        // TITLE_ONLY: the content NEVER LEAVES the phone. The redaction happens here, not on the Mac.
        val redacted = mode == Store.MODE_TITLE_ONLY

        Link.sendNotification(
            Protocol.notification(
                id = sbn.key,
                app = label,
                pkg = sbn.packageName,
                title = if (redacted) "" else title,
                text = if (redacted) "" else text,
                silent = forceSilent || unchanged ||
                    importanceOf(sbn) < NotificationManager.IMPORTANCE_DEFAULT,
                redacted = redacted,
                actions = if (redacted) emptyList() else actions,
                image = image,
                phoneInUse = power.isInteractive && !keyguard.isKeyguardLocked,
                call = n.category == Notification.CATEGORY_CALL,
            )
        )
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
        if (liveShapes.put(sbn.key, shape).let { it != null && it != shape }) hurryLive(sbn.key)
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

    private fun isLive(sbn: StatusBarNotification) = sbn.packageName != packageName && LiveActivities.isLive(sbn)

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
            bitmap.hasAlpha(),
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
    private data class Content(val mode: Int, val title: String, val text: String, val actions: List<Protocol.Action>)

    private val worker = HandlerThread("notification-relay").apply { start() }
    private val handler = Handler(worker.looper)
    private val pending = HashMap<String, Runnable>()
    private val lastSent = HashMap<String, Content>()
    private val sentImages = NotificationImage.Sent()
    /** What the Mac shows as under way, and when each was last sent (uptime clock). */
    private val live = HashMap<String, Pair<LiveActivity, Long>>()
    private class Waiting(var newest: StatusBarNotification)
    private val liveWaiting = HashMap<String, Waiting>()
    private val liveShapes = HashMap<String, Any>()
    /** When each notification was last posted, to tell a second message from a redraw. */
    private val postedAt = HashMap<String, Long>()

    companion object {
        private const val COALESCE_MS = 300L
        /** Long enough for an app that posts twice at once, too short to notice. */
        private const val FIRST_MS = 100L
        /** Time to read, seal and write one notification with its picture. */
        private const val SEND_MS = 400L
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
                posted.forEach { self.send(it, forceSilent = true) }
            }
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
