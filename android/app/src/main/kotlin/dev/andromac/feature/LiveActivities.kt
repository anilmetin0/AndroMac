// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.Notification
import android.content.Context
import android.content.pm.ApplicationInfo
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.AudioPlaybackConfiguration
import android.os.Build
import android.os.Parcelable
import android.os.SystemClock
import android.service.notification.StatusBarNotification
import android.view.View
import android.view.ViewGroup
import android.widget.Chronometer
import android.widget.FrameLayout
import android.widget.RemoteViews
import androidx.annotation.RequiresApi
import dev.andromac.core.LiveActivity
import dev.andromac.core.Protocol
import dev.andromac.core.Upcoming
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime

/**
 * Tells an activity under way (Android 16's Live Updates, One UI's Now Bar, and the timers and
 * routes of older versions) from the other ongoing notifications, and reads what it shows (PROTOCOL §5 `live`).
 */
object LiveActivities {

    fun isLive(context: Context, sbn: StatusBarNotification): Boolean {
        val n = sbn.notification
        if (rings(context, sbn)) return true
        if (n.flags and Notification.FLAG_ONGOING_EVENT == 0 || n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return false
        if (n.category == Notification.CATEGORY_CALL) return true
        // The player has its own place on the Mac.
        if (n.category == Notification.CATEGORY_TRANSPORT || n.extras.containsKey(Notification.EXTRA_MEDIA_SESSION)) return false
        // Installing apps is the phone's own housekeeping, even where the store makes it a Live Update.
        if (sbn.packageName in STORES) return false
        // FLAG_LOCAL_ONLY is not looked at: clocks set it on timers because a watch has its own.
        if (Build.VERSION.SDK_INT >= 36 && n.flags and Notification.FLAG_PROMOTED_ONGOING != 0) return true
        if (n.extras.getInt(SAMSUNG + "style") > 0) return true
        // A VPN or a sync service that counts its uptime is not something to follow.
        if (n.category == Notification.CATEGORY_SERVICE) return false
        // A bare progress bar is not enough: downloads, backups and syncs all have one.
        return n.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER) || n.category in FOLLOWED
    }

    /** An alarm or a timer that rings until somebody stops it. */
    private fun rings(context: Context, sbn: StatusBarNotification): Boolean {
        val n = sbn.notification
        if (n.flags and (Notification.FLAG_ONGOING_EVENT or Notification.FLAG_FOREGROUND_SERVICE) == 0) return false
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0 || n.actions.isNullOrEmpty()) return false
        return LiveActivity.rings(
            sbn.packageName, n.category == Notification.CATEGORY_ALARM, n.category == null, n.fullScreenIntent != null,
            counts = n.extras.containsKey(SAMSUNG + "chronometerRemoteViewTag"),
        ) { alarmSounds(context.getSystemService(AudioManager::class.java).activePlaybackConfigurations) }
    }

    fun alarmSounds(playing: List<AudioPlaybackConfiguration>) =
        playing.any { it.audioAttributes.usage == AudioAttributes.USAGE_ALARM }

    /** When the alarm or the event this announces begins; null unless the notification really says so. */
    fun startsAt(context: Context, sbn: StatusBarNotification, title: String, text: String): Long? {
        val n = sbn.notification
        val now = ZonedDateTime.now()
        val next = context.getSystemService(AlarmManager::class.java).nextAlarmClock
            ?.takeIf { it.showIntent?.creatorPackage == sbn.packageName }?.triggerTime
        val at = when {
            next != null && Upcoming.names("$title\n$text", Instant.ofEpochMilli(next).atZone(ZoneId.systemDefault())) -> next
            n.category != Notification.CATEGORY_EVENT && n.category != Notification.CATEGORY_REMINDER -> null
            n.`when` > now.toInstant().toEpochMilli() -> n.`when`
            else -> Upcoming.start(text, now)
        }
        return at?.takeIf { it - now.toInstant().toEpochMilli() in 1..Upcoming.AHEAD_MS }
    }

    /** Null when it is not a call. Dialers with a layout of their own do not say which one it is. */
    fun call(context: Context, n: Notification): LiveActivity.Call? {
        if (n.category != Notification.CATEGORY_CALL) return null
        val ringing = when (n.extras.getInt(CALL_TYPE)) {
            0 -> n.fullScreenIntent != null || context.getSystemService(AudioManager::class.java).mode == AudioManager.MODE_RINGTONE
            else -> n.extras.getInt(CALL_TYPE) == CALL_INCOMING
        }
        return if (ringing) LiveActivity.Call.RINGING else LiveActivity.Call.ONGOING
    }

    /**
     * What only a person changes, on the phone or from the Mac: the buttons (Pause becomes Resume)
     * and the moment a timer counts to. Cheap enough for every post, unlike [read].
     */
    fun shape(n: Notification): Any = Pair(
        n.actions.orEmpty().map { it.title?.toString() },
        n.`when`.takeIf { n.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER) || n.category == Notification.CATEGORY_CALL },
    )

    /** Null when there is nothing to show. Without [full] (Title only) no text leaves the phone. */
    fun read(context: Context, sbn: StatusBarNotification, label: String, full: Boolean): LiveActivity? {
        val n = sbn.notification
        val extras = n.extras
        // Rebuilding the notification inflates its style: only for the two whose numbers are nowhere else.
        val template = extras.getString(Notification.EXTRA_TEMPLATE).orEmpty()
        val style = if (template.endsWith("ProgressStyle") || template.endsWith("MetricStyle")) {
            runCatching { Notification.Builder.recoverBuilder(context, n).style }.getOrNull()
        } else null
        val metric = if (Build.VERSION.SDK_INT >= 37) metric(style) else null
        val progress = if (Build.VERSION.SDK_INT >= 36 && style is Notification.ProgressStyle) {
            LiveActivity.percent(style.progress, style.progressMax, style.isProgressIndeterminate)
        } else {
            LiveActivity.percent(
                extras.getInt(Notification.EXTRA_PROGRESS), extras.getInt(Notification.EXTRA_PROGRESS_MAX),
                extras.getBoolean(Notification.EXTRA_PROGRESS_INDETERMINATE),
            ) ?: LiveActivity.percent(extras.getInt(SAMSUNG + "progress"), extras.getInt(SAMSUNG + "progressMax"), false)
        }
        val timer = metric?.timer ?: if (extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER)) {
            LiveActivity.Timer(extras.getBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN), n.`when`)
        } else samsungTimer(context, sbn) ?: callTimer(context, sbn)
        val activity = LiveActivity(
            id = sbn.key, app = label, pkg = sbn.packageName, progress = progress, timer = timer, call = call(context, n),
            alarm = rings(context, sbn),
        )
        if (!full) return activity.takeIf { progress != null || timer != null || it.call != null || it.alarm }

        fun text(key: String) = extras.getCharSequence(key)?.toString().orEmpty()
        val title = text(Notification.EXTRA_TITLE).ifEmpty { metric?.label.orEmpty() }.ifEmpty { text(SAMSUNG + "primaryInfo") }
        // One UI's stopwatch puts the time it was posted at in the text, where it stands still beside
        // the running count.
        val text = text(Notification.EXTRA_TEXT).takeUnless { timer != null && LiveActivity.millis(it) != null }
            .orEmpty().ifEmpty { text(SAMSUNG + "secondaryInfo").trim() }
        val short = (if (Build.VERSION.SDK_INT >= 36) n.shortCriticalText else null) ?: metric?.value
            ?: if (timer == null) text(SAMSUNG + "chipExpandedText") else null
        if (title.isEmpty() && text.isEmpty() && progress == null && timer == null && !activity.alarm) return null
        return activity.copy(
            title = title, text = text, short = short.orEmpty(),
            actions = n.actions.orEmpty().mapIndexed { index, it ->
                Protocol.Action(it.title?.toString().orEmpty(), it.remoteInputs?.isNotEmpty() == true, call = callButton(n, index))
            },
        )
    }

    /** `CallStyle` itself puts hanging up first and, until the call is picked up, answering last. */
    fun callButton(n: Notification, index: Int): Protocol.CallButton? = when {
        n.extras.getInt(CALL_TYPE) == 0 -> null
        index == 0 -> Protocol.CallButton.END
        index == n.actions.lastIndex && n.extras.getInt(CALL_TYPE) != CALL_ONGOING -> Protocol.CallButton.ANSWER
        else -> null
    }

    /**
     * One UI's own clock and recorder carry their count only inside a view: read it off that view.
     * Only from apps that came with the phone and from those two, which some phones get from the
     * Galaxy Store: any other could put there a view that hangs or breaks whoever builds it.
     */
    private fun samsungTimer(context: Context, sbn: StatusBarNotification): LiveActivity.Timer? {
        val extras = sbn.notification.extras
        val tag = extras.getString(SAMSUNG + "chronometerRemoteViewTag") ?: return null
        if (sbn.packageName !in ONE_UI && !cameWithPhone(context, sbn.packageName)) return null
        val before = SystemClock.elapsedRealtime()
        val clock = runCatching {
            @Suppress("DEPRECATION")        // the typed getter is above minSdk
            val views = extras.getParcelable<Parcelable>(SAMSUNG + "chronometerRemoteView") as? RemoteViews
            views?.apply(context, FrameLayout(context))?.findViewWithTag<View>(tag) as? Chronometer
        }.getOrNull() ?: return null
        val now = SystemClock.elapsedRealtime()
        // A paused one never gets a base, only the text it stopped at.
        if (clock.base in before..now) {
            return LiveActivity.millis(clock.text.toString())?.let { LiveActivity.Timer(clock.isCountDown, paused = it) }
        }
        return LiveActivity.Timer(clock.isCountDown, System.currentTimeMillis() + clock.base - now)
    }

    /**
     * One UI's dialer says how long a call has been going on only in the clock of its own layout,
     * which stays hidden until somebody picks up.
     */
    private fun callTimer(context: Context, sbn: StatusBarNotification): LiveActivity.Timer? {
        val n = sbn.notification
        if (n.extras.getInt(CALL_TYPE) != CALL_ONGOING || !cameWithPhone(context, sbn.packageName)) return null
        val before = SystemClock.elapsedRealtime()
        val clock = runCatching {
            @Suppress("DEPRECATION")        // read, not set: a dialer with its own layout still puts it here
            (n.contentView ?: n.bigContentView)?.apply(context, FrameLayout(context))?.let(::visibleClock)
        }.getOrNull() ?: return null
        // One without a base stands at the moment it was made.
        return LiveActivity.Timer(false, System.currentTimeMillis() + clock.base - SystemClock.elapsedRealtime())
            .takeIf { clock.base in 1 until before }
    }

    private fun visibleClock(view: View): Chronometer? = when {
        view.visibility != View.VISIBLE -> null
        view is Chronometer -> view
        view is ViewGroup -> (0 until view.childCount).firstNotNullOfOrNull { visibleClock(view.getChildAt(it)) }
        else -> null
    }

    fun cameWithPhone(context: Context, pkg: String): Boolean = runCatching {
        context.packageManager.getApplicationInfo(pkg, 0).flags and ApplicationInfo.FLAG_SYSTEM != 0
    }.getOrDefault(false)

    /** `Notification.CallStyle`, by name: it is above minSdk. */
    private const val CALL_TYPE = "android.callType"
    private const val CALL_INCOMING = 1
    private const val CALL_ONGOING = 2

    /** The extras of One UI's live notifications (Now Bar), which its own apps use instead of Android's. */
    private const val SAMSUNG = "android.ongoingActivityNoti."
    private val ONE_UI = setOf(LiveActivity.ONE_UI_CLOCK, "com.sec.android.app.voicenote")

    private val STORES = setOf("com.android.vending", "com.sec.android.app.samsungapps", "com.android.providers.downloads")

    private class Metric(val label: String, val value: String?, val timer: LiveActivity.Timer?)

    /** Android 17 clocks post their count as a metric, with no title, text or chronometer. */
    @RequiresApi(37)
    private fun metric(style: Notification.Style?): Metric? {
        if (style !is Notification.MetricStyle) return null
        val metric = style.criticalMetric ?: style.metrics.firstOrNull() ?: return null
        val label = metric.label?.toString().orEmpty()
        fun text(value: Any?, unit: CharSequence?) = Metric(label, listOfNotNull(value, unit).joinToString(" "), null)
        return when (val value = metric.value) {
            is Notification.Metric.TimeDifference -> {
                val zero = value.zeroTime?.toEpochMilli()
                    ?: value.zeroElapsedRealtime?.let { System.currentTimeMillis() + it - SystemClock.elapsedRealtime() }
                Metric(label, null, LiveActivity.Timer(value.isTimer, zero ?: 0, value.pausedDuration?.toMillis()))
                    .takeIf { zero != null || value.pausedDuration != null }
            }
            is Notification.Metric.FixedInt -> text(value.value, value.unit)
            is Notification.Metric.FixedFloat -> text(value.value, value.unit)
            is Notification.Metric.FixedText -> text(value.value, value.unit)
            else -> Metric(label, null, null)
        }
    }

    @SuppressLint("InlinedApi")      // plain strings, compiled in: older versions just never see them
    private val FOLLOWED = setOf(
        Notification.CATEGORY_NAVIGATION, Notification.CATEGORY_STOPWATCH, Notification.CATEGORY_WORKOUT,
    )
}
