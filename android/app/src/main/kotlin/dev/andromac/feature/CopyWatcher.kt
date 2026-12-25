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
import android.util.Log
import android.view.View
import android.view.WindowManager
import android.view.WindowManager.LayoutParams
import android.view.accessibility.AccessibilityEvent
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
 * sees that a copy probably happened: a tap on a "Copy" button or a "Copied" toast. Then the invisible [ClipHelperActivity] takes focus for a moment and
 * reads it, the same path the Mac's request uses. A bound accessibility service is allowed to
 * start that activity from the background. It reads no window content (see the config xml).
 */
class CopyWatcher : AccessibilityService() {

    private val handler = Handler(Looper.getMainLooper())
    /** When a copy was seen with no link up; it is read once the link comes back. 0 when none. */
    @Volatile private var missedAt = 0L

    private val read = Runnable {
        if (!Store(this).syncClipboard) return@Runnable
        // The link often drops while the phone dozes and is back a few seconds after it wakes:
        // the copy made in between is read then, not lost.
        if (!Link.isConnected) {
            // Disconnected on purpose: what is copied then stays on the phone.
            missedAt = if (Link.restLeft > 0) 0L else SystemClock.elapsedRealtime()
            return@Runnable
        }
        missedAt = 0L
        runCatching { startActivity(ClipHelperActivity.getIntent(this, quiet = true)) }
            .onFailure { Log.i(Link.TAG, "copy watcher could not take focus: ${it.message}") }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        if (event.packageName == packageName || !looksLikeCopy(event)) return
        val click = event.eventType == AccessibilityEvent.TYPE_VIEW_CLICKED
        val sign = when {
            click -> CopySignals.Sign.TAP
            event.packageName == SYSTEM_UI -> CopySignals.Sign.SYSTEM_TOAST
            else -> CopySignals.Sign.APP_TOAST
        }
        if (!signals.shouldRead(sign, SystemClock.elapsedRealtime(), ClipboardBridge.lastFromMacAt)) return
        // Which signal fired, never what it said or in which app: enough to tell a missed copy from a stray read.
        Log.i(Link.TAG, "copy watcher: ${AccessibilityEvent.eventTypeToString(event.eventType)}")
        // The app writes the clip right after the tap; a toast already follows the write. A burst
        // of events is one read. An app that writes later than this is read at its toast.
        handler.removeCallbacks(read)
        handler.postDelayed(read, if (click) 200 else 0)
    }

    private fun looksLikeCopy(event: AccessibilityEvent): Boolean {
        val click = event.eventType == AccessibilityEvent.TYPE_VIEW_CLICKED
        // Not Android 13+'s "Copied" overlay: it reports only a bare FrameLayout, and on a Galaxy
        // S24 other SystemUI windows did too, several times an hour, each read taking focus.
        if (!click && event.className?.contains("Toast") != true) return false
        // Chrome's toolbar sends the label twice, as text and as description: each is checked alone.
        val words = (event.text.filterNotNull() + listOfNotNull(event.contentDescription)).map { it.toString().lowercase().trim() }
        if (!click) return words.any { copied.containsMatchIn(it) }
        val copyLabel = getString(android.R.string.copy).lowercase()
        return words.any { isCopyLabel(it) || it == copyLabel }
    }

    private val onLink: (Link.State) -> Unit = { state ->
        if (state is Link.State.Connected && missedAt != 0L &&
            SystemClock.elapsedRealtime() - missedAt < MISSED_MS
        ) handler.post(read)
    }

    override fun onServiceConnected() {
        running = true
        Link.addListener(onLink)
        getSystemService(NotificationManager::class.java).cancel(STUCK_ID)
        LinkService.startIfPaired(this)
    }

    override fun onInterrupt() = Unit

    override fun onDestroy() {
        running = false
        // Still on in Settings means Android dropped it, not the user: on a Galaxy S24 (Android
        // 17) it unbound this and another sideloaded app's service at once, with no update.
        val app = applicationContext
        if (isEnabled(app)) Handler(Looper.getMainLooper()).postDelayed({ warnIfStuck(app) }, 10_000)
        handler.removeCallbacks(read)
        Link.removeListener(onLink)
        super.onDestroy()
    }

    companion object {
        private val signals = CopySignals()

        /** The read found nothing new. */
        fun foundNothing() = signals.foundNothing()

        /** A copy missed while offline still goes if the link is back within this. */
        private const val MISSED_MS = 60_000L
        private const val STUCK_ID = 12
        private const val SYSTEM_UI = "com.android.systemui"

        /** True while Android has this service bound in this process. */
        @Volatile
        var running = false
            private set

        /**
         * On in Settings but not bound. After an app update a Galaxy S24 (Android 17) left the
         * service like this every time; only turning it off and on again in Settings brings it
         * back, and the app cannot do that itself.
         */
        fun isStuck(ctx: Context): Boolean = isEnabled(ctx) && !running

        /** Tell the user, after giving Android time to bind it again on its own. */
        fun warnIfStuck(ctx: Context) {
            if (!isStuck(ctx)) return
            if (heal(ctx)) {
                Handler(Looper.getMainLooper()).postDelayed({ if (isStuck(ctx)) notifyStuck(ctx) }, 5_000)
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
            Log.i(Link.TAG, "copy watcher was stuck; turning it off and on again")
            // Android reads the setting through an observer, which may fold two quick writes into one.
            Handler(Looper.getMainLooper()).postDelayed({
                val _ = runCatching { Settings.Secure.putString(cr, key, all) }
            }, 1_000)
            return true
        }

        private fun notifyStuck(ctx: Context) {
            val open = PendingIntent.getActivity(
                ctx, STUCK_ID, Permission.accessibility(ctx).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val n = Notification.Builder(ctx, LinkService.CHANNEL_CLIP)
                .setSmallIcon(R.drawable.ic_clipboard)
                .setContentTitle(ctx.getString(R.string.copy_watcher_stuck_title))
                .setContentText(ctx.getString(R.string.copy_watcher_stuck_body))
                .setStyle(Notification.BigTextStyle().bigText(ctx.getString(R.string.copy_watcher_stuck_body)))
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
         * mentions copying is not a copy.
         */
        internal fun isCopyLabel(label: String): Boolean = label.length <= 40 && copyWord.containsMatchIn(label)

        // shortcut: English and Turkish words only, plus the system's own "Copy"; add a locale when someone needs it.
        private val copyWord = Regex("""(?<![\p{L}\d])(copy|kopyala)(?![\p{L}\d])""")
        private val copied = Regex("""copied|kopyaland""")
    }
}
