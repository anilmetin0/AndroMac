// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.WallpaperManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.provider.Settings
import dev.andromac.BuildConfig
import dev.andromac.core.Journal
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.RingerLoan
import dev.andromac.core.Store
import dev.andromac.ui.setup.ScreenSetupActivity
import dev.andromac.ui.setup.ScreenSetupActivity.Companion.ADB_WIFI_ENABLED
import org.json.JSONObject

/**
 * Ringer mode and media volume, reported to the Mac and settable from it (PROTOCOL §5 `system`,
 * `system_control`). Also whether Wireless debugging is on, which is what the Mac's screen
 * mirroring (scrcpy over adb) needs, and a shortcut that opens that switch.
 *
 * These are the two things people reach across the desk for while the phone is in a bag: silence
 * it, or turn the music down. The state is pushed on connect and whenever it changes on the phone,
 * so the Mac's controls always show the phone's own answer rather than the last thing the Mac
 * asked for.
 *
 * PLATFORM CONSTRAINT — silencing needs Do Not Disturb access ([NotificationManager
 * .isNotificationPolicyAccessGranted]), a grant separate from the notification access the app
 * already asks for. Without it `setRingerMode(SILENT)` throws, so `can_silence` travels with the
 * state and the Mac disables the button instead of sending a command that can only fail.
 */
class SystemBridge(private val context: Context, private val store: Store) {

    private val audio = context.getSystemService(AudioManager::class.java)
    private val notifications = context.getSystemService(NotificationManager::class.java)

    /**
     * Both watchers deliver on this thread, and [report] writes to the socket — a broadcast or a
     * settings change arriving on the main thread would be a `NetworkOnMainThreadException`.
     */
    private val thread = HandlerThread("andromac-system").apply { start() }
    private val handler = Handler(thread.looper)

    /**
     * Ringer, Do Not Disturb, its access and the next alarm change with a broadcast; volume and Wireless debugging
     * only through settings observers.
     */
    private val ringerWatcher = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            forgetEndedDnd()
            if (store.ringerLoan?.let { it.set != ringer() } == true) store.ringerLoan = null
            report()
        }
    }

    /**
     * The Mac left in the middle of the call it silenced the phone for, and nobody else gives the
     * ringer back. Time asleep does not count towards the wait, as with the link's own (ENERGY).
     */
    private val returnRinger = Runnable { giveBackRinger(context) }

    private fun returnRingerLater() {
        if (store.ringerLoan != null) handler.postDelayed(returnRinger, RINGER_RETURN_MS)
    }

    /**
     * `Settings.System` is observed as a whole, because the per-stream volume keys differ between
     * versions and manufacturers, but only a change to a volume key or to Wireless debugging is
     * worth the binder calls in [report]. Brightness, screen timeout and the rest are dropped here.
     */
    private val settingsWatcher = object : ContentObserver(handler) {
        override fun onChange(selfChange: Boolean) = report()

        override fun onChange(selfChange: Boolean, uri: Uri?) {
            val key = uri?.lastPathSegment
            if (uri == null || key == null || key.startsWith("volume") || key == ADB_WIFI_ENABLED) report()
        }
    }

    /** The Mac asks for Touch ID before it opens the phone's screen when this is long ago. */
    private val unlockWatcher = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) = noteUnlock()
    }

    private val wallpaperWatcher = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) = report()
    }

    private fun noteUnlock() {
        val now = System.currentTimeMillis() / 1000
        // An unlock an hour after the last one told is news; the ones between are not worth the radio.
        if (now - (unlocked ?: 0) in 0 until UNLOCK_STEP_S) return
        unlocked = now
        report()
    }

    private var watching = false

    // Compare the values before building JSON. A failed enqueue must remain retryable.
    @Volatile private var lastSent: Protocol.SystemState? = null

    /** Also without a link: what the owner turns on or off meanwhile is no longer the Mac's to undo. */
    init {
        runCatching {
            context.registerReceiver(
                ringerWatcher,
                IntentFilter(AudioManager.RINGER_MODE_CHANGED_ACTION).apply {
                    addAction(NotificationManager.ACTION_INTERRUPTION_FILTER_CHANGED)
                    addAction(NotificationManager.ACTION_NOTIFICATION_POLICY_ACCESS_GRANTED_CHANGED)
                    addAction(AlarmManager.ACTION_NEXT_ALARM_CLOCK_CHANGED)
                },
                null, handler,
            )
        }.onFailure { Journal.i("ringer watcher not registered: ${it.message}") }
        returnRingerLater()      // the process ended while it was owed
    }

    /** Called when the link comes up: the Mac gets the current state and every change after it. */
    fun start() {
        lastSent = null
        handler.removeCallbacks(returnRinger)
        if (!context.getSystemService(KeyguardManager::class.java).isDeviceLocked) unlocked = System.currentTimeMillis() / 1000
        report()
        if (watching) return
        watching = true
        runCatching {
            context.registerReceiver(unlockWatcher, IntentFilter(Intent.ACTION_USER_PRESENT), null, handler)
            // No public broadcast carries a volume change, but the value lives in Settings.System
            // and the observer fires on every step of the hardware keys.
            @Suppress("DEPRECATION")    // the listener for its colours is silent on One UI
            context.registerReceiver(wallpaperWatcher, IntentFilter(Intent.ACTION_WALLPAPER_CHANGED), null, handler)
            context.contentResolver.registerContentObserver(
                Settings.System.CONTENT_URI, true, settingsWatcher
            )
            context.contentResolver.registerContentObserver(
                Settings.Global.getUriFor(ADB_WIFI_ENABLED), false, settingsWatcher
            )
        }.onFailure { Journal.i("system watchers not registered: ${it.message}") }
    }

    /** The service is going away for good; the watcher thread goes with it. */
    fun close() {
        stop()
        val _ = runCatching { context.unregisterReceiver(ringerWatcher) }
        thread.quitSafely()
    }

    fun stop() {
        if (!watching) return
        watching = false
        val _ = runCatching { context.unregisterReceiver(unlockWatcher) }
        val _ = runCatching { context.unregisterReceiver(wallpaperWatcher) }
        val _ = runCatching { context.contentResolver.unregisterContentObserver(settingsWatcher) }
        returnRingerLater()
    }

    /** Send the current ringer and volume. Cheap: one small message, only on connect or a change. */
    fun report() {
        val ringer = ringerName()
        if (ringer != "silent" && store.silentFromMac) store.silentFromMac = false
        if (!Link.isConnected) return
        val state = Protocol.SystemState(
            ringer = ringer,
            volume = runCatching { audio.getStreamVolume(AudioManager.STREAM_MUSIC) }.getOrDefault(0),
            volumeMax = runCatching { audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC) }.getOrDefault(0),
            canSilence = canSilence(),
            wirelessDebugging = ScreenSetupActivity.wirelessDebugging(context),
            streams = STREAMS.mapValues { (_, stream) ->
                runCatching { audio.getStreamVolume(stream) to audio.getStreamMaxVolume(stream) }.getOrDefault(0 to 0)
            },
            unlocked = unlocked,
            dnd = doNotDisturb() && !store.silentFromMac,
            nextAlarm = context.getSystemService(AlarmManager::class.java).nextAlarmClock?.let { it.triggerTime / 1000 },
            wallpaper = runCatching { WallpaperManager.getInstance(context).getWallpaperId(WallpaperManager.FLAG_SYSTEM) }.getOrNull()?.takeIf { it > 0 },
            debuggingSwitch = maySwitchDebugging(),
        )
        if (state != lastSent && Link.send(state.json())) lastSent = state
    }

    /** One `system_control` from the Mac. Ringer and volume report back, so the Mac sees the result. */
    fun control(msg: JSONObject) {
        when (msg.optString("cmd")) {
            "ringer" -> setRinger(msg.optString("mode"), msg.optBoolean("temporary"))
            "volume" -> setVolume(msg.optInt("level", -1), msg.optString("stream", "music"))
            "dnd" -> setDnd(msg.optBoolean("on"))
            "test_notification" -> testNotification()
            "open_debugging" -> openDebugging()
            "report" -> { lastSent = null; report() }
        }
    }

    private fun setRinger(mode: String, temporary: Boolean) {
        val value = when (mode) {
            "normal" -> AudioManager.RINGER_MODE_NORMAL
            "vibrate" -> AudioManager.RINGER_MODE_VIBRATE
            "silent" -> AudioManager.RINGER_MODE_SILENT
            else -> return
        }
        // Android turns Do Not Disturb on along with silence. Reported, it would turn the Mac's own on.
        // Noted first: the filter changes a moment after the ringer, and [report] forgets it if refused.
        if (mode == "silent" && !doNotDisturb()) store.silentFromMac = true
        // Both silencing and coming back out of silence go through the Do Not Disturb policy on
        // recent Android versions, so the failure is caught rather than assumed away.
        runCatching {
            val now = audio.ringerMode
            audio.ringerMode = value
            store.ringerLoan = RingerLoan.after(store.ringerLoan, now, value, temporary)
        }.onFailure { Journal.i("ringer change refused: ${it.message}") }
        report()
    }

    /**
     * Since Android 15 this is a mode of AndroMac's own: turning it off never ends the Do Not Disturb
     * the user, a schedule or another app has on. One that is on already is left alone, or AndroMac's
     * would go on behind it after the user turns theirs off.
     */
    private fun setDnd(on: Boolean) {
        if (on && doNotDisturb() && !store.silentFromMac) return
        runCatching {
            notifications.setInterruptionFilter(
                if (on) NotificationManager.INTERRUPTION_FILTER_PRIORITY else NotificationManager.INTERRUPTION_FILTER_ALL
            )
            store.dndFromMac = on
            if (on) store.silentFromMac = false
        }.onFailure { Journal.i("Do Not Disturb change refused: ${it.message}") }
        report()
    }

    private fun setVolume(level: Int, name: String) {
        if (level < 0) return
        val stream = if (name == "music") AudioManager.STREAM_MUSIC else STREAMS[name] ?: return
        val max = runCatching { audio.getStreamMaxVolume(stream) }.getOrDefault(0)
        // Ring and notification at 0 mean a silent ringer, which Android refuses without Do Not
        // Disturb access; the refusal is caught and the report puts the Mac's slider back.
        runCatching { audio.setStreamVolume(stream, level.coerceIn(0, max), 0) }
            .onFailure { Journal.i("volume change refused: ${it.message}") }
        report()
    }

    /**
     * Posts a notification to this phone and lets it travel the normal way — the listener picks it
     * up and mirrors it to the Mac ([NotificationRelay]). That is the point: it proves the whole
     * chain, so when nothing appears on the Mac the missing piece is a permission on the phone
     * rather than anything the Mac could show.
     */
    private fun testNotification() {
        notifications.createNotificationChannel(
            NotificationChannel(
                CHANNEL_TEST, context.getString(R.string.channel_test),
                NotificationManager.IMPORTANCE_DEFAULT,
            )
        )
        notifications.notify(
            NOTIF_TEST,
            Notification.Builder(context, CHANNEL_TEST)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(context.getString(R.string.test_notification_title))
                .setContentText(context.getString(R.string.test_notification_body))
                .setAutoCancel(true)
                .setTimeoutAfter(TEST_TIMEOUT_MS)
                .build()
        )
    }

    /**
     * The Mac asked to show the screen and Wireless debugging is off. With the user's leave this app turns it on. Where it has shown it before, only
     * the switch is missing; else (also when the phone wants to be paired again) the steps are explained ([ScreenSetupActivity]). Starting an activity from
     * the background needs "Display over other apps"; without it the same page rides a notification.
     */
    private fun openDebugging() {
        if (maySwitchDebugging() != true || ScreenSetupActivity.wirelessDebugging(context)) return askForDebugging()
        val _ = runCatching { Settings.Global.putInt(context.contentResolver, ADB_WIFI_ENABLED, 1) }
        // Android turns it off again at once on a network the user has not trusted, and asks about that itself.
        handler.postDelayed({ if (!ScreenSetupActivity.wirelessDebugging(context)) askForDebugging() }, 2_000)
    }

    /** Given over adb by the Mac, once its user has asked for that (see the manifest); null where it is not to be asked for. */
    private fun maySwitchDebugging(): Boolean? =
        if (BuildConfig.FROM_PLAY || !Protocol.debuggingSwitch(Build.VERSION.SDK_INT, Build.VERSION.SECURITY_PATCH)) null
        else context.checkSelfPermission(android.Manifest.permission.WRITE_SECURE_SETTINGS) == PackageManager.PERMISSION_GRANTED

    private fun askForDebugging() {
        val known = store.shownOnMac && !ScreenSetupActivity.wirelessDebugging(context) && ScreenSetupActivity.developerOptions(context) != false
        val intent = (if (known) ScreenSetupActivity.switchPage(context) else Intent(context, ScreenSetupActivity::class.java))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

        if (Settings.canDrawOverlays(context) &&
            runCatching { context.startActivity(intent) }.isSuccess
        ) return

        notifications.createNotificationChannel(
            NotificationChannel(
                CHANNEL_MIRROR, context.getString(R.string.channel_mirror),
                NotificationManager.IMPORTANCE_HIGH,
            )
        )
        val open = PendingIntent.getActivity(
            context, REQ_DEBUGGING, intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        notifications.notify(
            NOTIF_DEBUGGING,
            Notification.Builder(context, CHANNEL_MIRROR)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(context.getString(R.string.mirror_debugging_title))
                .setContentText(context.getString(if (known) R.string.mirror_debugging_body else R.string.mirror_steps_body))
                .setContentIntent(open)
                .setAutoCancel(true)
                .setTimeoutAfter(DEBUGGING_TIMEOUT_MS)
                .build()
        )
    }

    private fun doNotDisturb(): Boolean =
        runCatching { notifications.currentInterruptionFilter }.getOrDefault(NotificationManager.INTERRUPTION_FILTER_ALL)
            .let { it != NotificationManager.INTERRUPTION_FILTER_ALL && it != NotificationManager.INTERRUPTION_FILTER_UNKNOWN }

    /** Ended on the phone: one turned on there later is the owner's own, not for [endDnd]. */
    private fun forgetEndedDnd() {
        if (store.dndFromMac && !doNotDisturb()) store.dndFromMac = false
    }

    private fun ringer(): Int? = runCatching { audio.ringerMode }.getOrNull()

    private fun ringerName(): String = when (ringer()) {
        AudioManager.RINGER_MODE_SILENT -> "silent"
        AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
        else -> "normal"
    }

    private fun canSilence(): Boolean =
        runCatching { notifications.isNotificationPolicyAccessGranted }.getOrDefault(false)

    companion object {
        /** The test notification's own channel: [NotificationRelay] lets our package through on it. */
        const val CHANNEL_TEST = "andromac.test"
        private const val NOTIF_TEST = 7
        /** It has done its job the moment it reaches the Mac; it should not linger in the shade. */
        private const val TEST_TIMEOUT_MS = 30_000L

        /**
         * Ends the Do Not Disturb the Mac turned on here. Called without a link, once no "off" can
         * come over it: a report on it would read as the owner's choice and end the Mac's Focus too.
         */
        fun endDnd(context: Context) {
            val store = Store(context)
            if (!store.dndFromMac) return
            store.dndFromMac = false
            runCatching {
                context.getSystemService(NotificationManager::class.java)
                    .setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_ALL)
            }.onFailure { Journal.i("Do Not Disturb change refused: ${it.message}") }
        }

        /** Puts the ringer back to what it was before the Mac silenced it for a call, if nobody moved it since. */
        fun giveBackRinger(context: Context) {
            val store = Store(context)
            val loan = store.ringerLoan ?: return
            store.ringerLoan = null
            val audio = context.getSystemService(AudioManager::class.java)
            runCatching { if (audio.ringerMode == loan.set) audio.ringerMode = loan.before }
                .onFailure { Journal.i("ringer change refused: ${it.message}") }
        }

        private const val RINGER_RETURN_MS = 5 * 60_000L

        /** Survives a reconnect made while the phone is locked. */
        @Volatile private var unlocked: Long? = null
        private const val UNLOCK_STEP_S = 3600L

        private const val CHANNEL_MIRROR = "andromac.mirror"
        private const val NOTIF_DEBUGGING = 8
        private const val REQ_DEBUGGING = 9
        private const val DEBUGGING_TIMEOUT_MS = 120_000L

        /** The streams besides media that the Mac's Sound module can set, by their wire name. */
        private val STREAMS = mapOf(
            "ring" to AudioManager.STREAM_RING,
            "notification" to AudioManager.STREAM_NOTIFICATION,
            "alarm" to AudioManager.STREAM_ALARM,
        )
    }
}
