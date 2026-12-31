// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.accessibilityservice.AccessibilityService
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.PixelFormat
import android.os.Build
import android.provider.Settings
import android.os.Handler
import android.os.LocaleList
import android.os.Looper
import android.os.SystemClock
import android.view.View
import android.view.WindowManager
import android.view.WindowManager.LayoutParams
import android.view.accessibility.AccessibilityEvent
import dev.andromac.core.Journal
import dev.andromac.R
import dev.andromac.core.CopySignals
import dev.andromac.core.Link
import dev.andromac.core.Store
import dev.andromac.net.LinkService
import dev.andromac.ui.setup.Permission

/**
 * Notices a copy on the phone so it reaches the Mac without the user asking.
 *
 * Android 10+ still lets no background app read the clipboard, this service included. It only
 * sees that a copy probably happened: a tap on a "Copy" button or a toast about it. Then a window
 * of one pixel takes focus for a moment and reads it ([Reader]). It reads no window content (see
 * the config xml).
 */
class CopyWatcher : AccessibilityService() {

    private val handler = Handler(Looper.getMainLooper())
    /** When a copy was seen with no link up; it is read once the link comes back. 0 when none. */
    @Volatile private var missedAt = 0L

    /** The tap is the sign being read for: an app may still be about to write its copy. */
    private var tapped = false
    private var reader: Reader? = null

    private val read = Runnable {
        if (!Store(this).syncClipboard) return@Runnable
        // The link often drops while the phone dozes and is back a few seconds after it wakes:
        // the copy made in between is read then, not lost.
        if (!Link.isConnected) {
            // Disconnected on purpose: what is copied then stays on the phone.
            missedAt = if (Link.resting) 0L else SystemClock.elapsedRealtime()
            return@Runnable
        }
        missedAt = 0L
        readNow(if (tapped) WRITE_MS else 0L)
    }

    /** Reads the clipboard and sends it if it is new; for [wait] ms more when nothing new is there yet. */
    private fun readNow(wait: Long) {
        reader?.close()
        val next = Reader(wait)
        val params = LayoutParams(
            1, 1, LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            LayoutParams.FLAG_ALT_FOCUSABLE_IM or LayoutParams.FLAG_NOT_TOUCHABLE or LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT,
        )
        runCatching { getSystemService(WindowManager::class.java).addView(next, params) }
            .onSuccess { reader = next }
            .onFailure { Journal.i("copy watcher could not take focus: ${it.message}") }
    }

    /**
     * Android gives the clipboard to the app whose window has focus. An accessibility service may add
     * a window of its own, which is quicker than an activity and leaves the app underneath running;
     * with the flag for it, the keyboard stays open too.
     */
    private inner class Reader(private val wait: Long) : View(this), ClipboardManager.OnPrimaryClipChangedListener {
        /** Right after a tap the clipboard may still hold the copy before this one, which is not what was meant. */
        private val since = if (wait > 0) System.currentTimeMillis() - TAP_MS else 0L
        private val clipboard = getSystemService(ClipboardManager::class.java)
        // View's own postDelayed and removeCallbacks: its `handler` is null until the window is attached.
        private val giveUp = Runnable { if (hasWindowFocus()) signals.foundNothing(); close() }
        private var asked = false

        override fun onAttachedToWindow() {
            super.onAttachedToWindow()
            // Focus never comes while a screen that allows no windows over it is in front.
            postDelayed(giveUp, FOCUS_MS)
        }

        override fun onWindowFocusChanged(hasWindowFocus: Boolean) {
            super.onWindowFocusChanged(hasWindowFocus)
            if (!hasWindowFocus || asked) return
            asked = true
            if (sent()) return close()
            removeCallbacks(giveUp)
            clipboard.addPrimaryClipChangedListener(this)
            postDelayed(giveUp, wait)
        }

        override fun onPrimaryClipChanged() { if (sent()) close() }

        private fun sent() = ClipboardBridge(this@CopyWatcher, Store(this@CopyWatcher)).sendCurrentClipIfNew(since)

        fun close() {
            if (reader !== this) return
            reader = null
            removeCallbacks(giveUp)
            clipboard.removePrimaryClipChangedListener(this)
            getSystemService(WindowManager::class.java).removeView(this)
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        if (event.packageName == packageName || !looksLikeCopy(event)) return
        val click = event.eventType == AccessibilityEvent.TYPE_VIEW_CLICKED
        val sign = when {
            click -> CopySignals.Sign.TAP
            event.packageName == ANDROID -> CopySignals.Sign.READER_TOAST
            event.packageName == SYSTEM_UI -> CopySignals.Sign.SYSTEM_TOAST
            else -> CopySignals.Sign.APP_TOAST
        }
        if (!signals.shouldRead(sign, SystemClock.elapsedRealtime(), ClipboardBridge.lastFromMacAt)) return
        // Which signal fired, never what it said or in which app: enough to tell a missed copy from a stray read.
        Journal.i("copy watcher: ${AccessibilityEvent.eventTypeToString(event.eventType)}")
        // Android reports a tap once the app has dealt with it, so most copies are there already.
        // A burst of events is one read.
        tapped = click
        handler.removeCallbacks(read)
        handler.post(read)
    }

    private fun looksLikeCopy(event: AccessibilityEvent): Boolean {
        val click = event.eventType == AccessibilityEvent.TYPE_VIEW_CLICKED
        // Not Android 13+'s "Copied" overlay: it reports only a bare FrameLayout, and on a
        // phone other SystemUI windows did too, several times an hour, each read taking focus.
        if (!click && event.className?.contains("Toast") != true) return false
        if (!click && event.packageName == ANDROID) return systemReaders().any { name -> event.text.any { it?.contains(name) == true } }
        // Chrome's toolbar sends the label twice, as text and as description: each is checked alone.
        val words = (event.text.filterNotNull() + listOfNotNull(event.contentDescription)).map { it.toString().lowercase().trim() }
        if (!click) return words.any { copied.containsMatchIn(it) }
        val copyLabel = getString(android.R.string.copy).lowercase()
        val button = event.className?.let { it.endsWith("Button") || it.endsWith("ImageView") } == true
        return words.any { isCopyLabel(it, button) || it == copyLabel }
    }

    private var readers: Pair<LocaleList, List<String>>? = null

    /**
     * The names of the system's own apps that read every copy in the background. A Galaxy has one, Link to Windows:
     * Android says "Link to Windows pasted from your clipboard" at once, and SystemUI's "Copied" waits the
     * 4 seconds that toast is up. An app the user pastes into gets the same words, so the name decides.
     */
    private fun systemReaders(): List<String> {
        if (Build.VERSION.SDK_INT < 33) return emptyList()
        // Android's words are in the phone's language, which need not be this app's.
        val language = getSystemService(android.app.LocaleManager::class.java).systemLocales
        readers?.takeIf { it.first == language }?.let { return it.second }
        val phone = Configuration().apply { setLocales(language) }
        return packageManager.getPackagesHoldingPermissions(arrayOf("android.permission.READ_CLIPBOARD_IN_BACKGROUND"), 0)
            .filter { it.packageName != ANDROID && it.packageName != SYSTEM_UI }
            .mapNotNull { info ->
                val app = info.applicationInfo?.takeIf { it.labelRes != 0 } ?: return@mapNotNull null
                runCatching { packageManager.getResourcesForApplication(app, phone).getString(app.labelRes) }.getOrNull()
            }.filter { it.isNotBlank() }.also { readers = language to it }
    }

    private val onLink: (Link.State) -> Unit = { state ->
        if (state is Link.State.Connected && missedAt != 0L &&
            SystemClock.elapsedRealtime() - missedAt < MISSED_MS
        ) handler.post { tapped = false; read.run() }
    }

    override fun onServiceConnected() {
        bound = this
        Store(this).copyWatcherOn = true
        Link.addListener(onLink)
        getSystemService(NotificationManager::class.java).cancel(STUCK_ID)
        LinkService.startIfPaired(this)
    }

    override fun onInterrupt() = Unit

    override fun onDestroy() {
        bound = null
        reader?.close()
        // Still on in Settings means Android dropped it, not the user: on a phone (Android
        // 17) it unbound this and another sideloaded app's service at once, with no update.
        val app = applicationContext
        if (isEnabled(app)) checkSoon(app, 10_000) else Store(app).copyWatcherOn = false
        handler.removeCallbacks(read)
        Link.removeListener(onLink)
        super.onDestroy()
    }

    companion object {
        private val signals = CopySignals()

        /** The Mac asked for the clipboard. False while the service is not on. */
        fun readForMac(): Boolean {
            val service = bound ?: return false
            service.handler.post { service.readNow(0L) }
            return true
        }

        /** How long an app gets to write its copy after the tap, and Android to give focus. */
        private const val WRITE_MS = 600L
        private const val FOCUS_MS = 1_000L
        /** An app writes its copy before Android reports the tap, by less than this. */
        private const val TAP_MS = 1_500L

        /** A copy missed while offline still goes if the link is back within this. */
        private const val MISSED_MS = 60_000L
        private const val STUCK_ID = 12
        private const val SYSTEM_UI = "com.android.systemui"
        private const val ANDROID = "android"

        @Volatile private var bound: CopyWatcher? = null

        /** True while Android has this service bound in this process. */
        val running get() = bound != null

        /**
         * On in Settings but not bound. After an app update a phone (Android 17) left the
         * service like this every time; only turning it off and on again in Settings brings it
         * back, and the app cannot do that itself.
         */
        fun isStuck(ctx: Context): Boolean = isEnabled(ctx) && !running

        private val later = Handler(Looper.getMainLooper())

        /** One check at a time: Android can drop and bind the service again many times a minute. */
        fun checkSoon(ctx: Context, delay: Long) {
            later.removeCallbacksAndMessages(null)
            later.postDelayed({ warnIfStuck(ctx) }, delay)
        }

        /**
         * Tell the user, after giving Android time to bind it again on its own. Once also when it is gone from
         * Settings: a force stop takes it off that list and kills the process, so [onDestroy] never ran, and
         * copies then reached the Mac only when its panel was opened.
         */
        private fun warnIfStuck(ctx: Context) {
            val store = Store(ctx)
            if (!isEnabled(ctx) && store.copyWatcherOn) {
                store.copyWatcherOn = false
                if (store.syncClipboard) notifyStuck(ctx, R.string.copy_watcher_gone_body)
            }
            if (!isStuck(ctx)) return
            if (heal(ctx)) {
                later.postDelayed({ if (isStuck(ctx)) notifyStuck(ctx) }, 5_000)
                return
            }
            notifyStuck(ctx)
        }

        /**
         * Turns this service off and on again, as the user would in Settings, where the app holds
         * WRITE_SECURE_SETTINGS (granted over adb, see the manifest). False without it.
         */
        private fun heal(ctx: Context): Boolean {
            if (ctx.checkSelfPermission(android.Manifest.permission.WRITE_SECURE_SETTINGS) !=
                android.content.pm.PackageManager.PERMISSION_GRANTED
            ) return false
            val cr = ctx.contentResolver
            val key = Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
            val all = Settings.Secure.getString(cr, key).orEmpty()
            val me = ComponentName(ctx, CopyWatcher::class.java)
            val others = all.split(':').filter { it.isNotBlank() && ComponentName.unflattenFromString(it) != me }
            if (runCatching { Settings.Secure.putString(cr, key, others.joinToString(":")) }.isFailure) return false
            Journal.i("copy watcher was stuck; turning it off and on again")
            // Android reads the setting through an observer, which may fold two quick writes into one.
            Handler(Looper.getMainLooper()).postDelayed({
                val _ = runCatching { Settings.Secure.putString(cr, key, all) }
            }, 1_000)
            return true
        }

        private fun notifyStuck(ctx: Context, body: Int = R.string.copy_watcher_stuck_body) {
            val open = PendingIntent.getActivity(
                ctx, STUCK_ID, Permission.accessibility(ctx).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val n = Notification.Builder(ctx, LinkService.CHANNEL_CLIP)
                .setSmallIcon(R.drawable.ic_clipboard)
                .setContentTitle(ctx.getString(R.string.copy_watcher_stuck_title))
                .setContentText(ctx.getString(body))
                .setStyle(Notification.BigTextStyle().bigText(ctx.getString(body)))
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
            ctx.getSystemService(NotificationManager::class.java).notify(STUCK_ID, n)
        }

        /** Whether the user turned this service on in Accessibility settings. */
        fun isEnabled(ctx: Context): Boolean =
            Settings.Secure.getString(ctx.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES).orEmpty()
                .contains(ComponentName(ctx, CopyWatcher::class.java).flattenToString())

        /**
         * A button that copies: "Copy", "Copy link address", "Kodu kopyala", "Copy 123456". Long
         * labels are left out: a clicked list row reports all its text, and a chat message that
         * mentions copying is not a copy. A [button] may have one: Chrome's reads "Copy link to
         * webpage", the page's title and its site.
         */
        internal fun isCopyLabel(label: String, button: Boolean = false): Boolean =
            (button || label.length <= 40) && copyWord.containsMatchIn(label)

        // shortcut: English and Turkish words only, plus the system's own "Copy"; add a locale when someone needs it.
        private val copyWord = Regex("""(?<![\p{L}\d])(copy|kopyala)(?![\p{L}\d])""")
        private val copied = Regex("""copied|kopyaland""")
    }
}
