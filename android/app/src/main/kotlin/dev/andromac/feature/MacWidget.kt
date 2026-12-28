// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.appwidget.AppWidgetProviderInfo
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.os.Process
import android.os.SystemClock
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import dev.andromac.BuildConfig
import dev.andromac.core.Journal
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.Store
import dev.andromac.core.WidgetSize
import dev.andromac.ui.ClipHelperActivity
import dev.andromac.ui.HomeActivity
import java.text.NumberFormat

/**
 * The home screen widget: the Mac, its battery, what it plays, and the three things done from here
 * most. It has no timer of its own; [dev.andromac.net.LinkService] redraws it when the link changes.
 */
class MacWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        draw(context, manager, ids, WidgetSize.MAC)
        watchSong(context)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        onUpdate(context, manager, intArrayOf(id))

    override fun onDeleted(context: Context, ids: IntArray) = watchSong(context)

    override fun onReceive(context: Context, intent: Intent) {
        val key = intent.getStringExtra(EXTRA_KEY) ?: return super.onReceive(context, intent)
        // The Mac has one key for play and pause: a second press before it answered would undo the first.
        val now = SystemClock.elapsedRealtime()
        if (key == "play" && now - played < 1_000) return
        if (key == "play") played = now
        Link.send(Protocol.macControl("media").put("key", key))
    }

    /** What a widget shows, whatever its size. */
    private class Content(
        val name: String, val status: String, val short: String, val battery: Protocol.MacBattery?,
        val connected: Boolean, val paired: Boolean, val song: Protocol.MacSong? = null,
    )

    companion object {
        private var played = -1_000L

        private const val EXTRA_KEY = "key"
        private const val LOW = 20
        /** Where the level is the largest text. */
        private val LEVEL_FIRST = setOf(WidgetSize.SQUARE_LOW, WidgetSize.SQUARE, WidgetSize.SQUARE_SONG, WidgetSize.RING_NAME)

        fun update(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            for ((provider, spots) in listOf(MacWidget::class.java to WidgetSize.MAC, MacBatteryWidget::class.java to WidgetSize.BATTERY)) {
                draw(context, manager, manager.getAppWidgetIds(ComponentName(context, provider)), spots)
            }
        }

        private var watching = false

        /** A button of the Mac's player, for a widget or a notification. */
        internal fun press(context: Context, key: String): PendingIntent = PendingIntent.getBroadcast(
            context, key.hashCode(), Intent(context, MacWidget::class.java).putExtra(EXTRA_KEY, key),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        /**
         * The Mac tells what it plays only while a widget shows that and the screen is on: one message
         * for each change, none for its volume (PROTOCOL §5 `watch`).
         */
        @Synchronized
        fun watchSong(context: Context) {
            val on = Link.state is Link.State.Connected && Link.macControllable == true &&
                context.getSystemService(PowerManager::class.java).isInteractive && showsSong(context)
            if (on == watching) return
            watching = on
            Link.watchMac(MacWidget, on, songOnly = true)
        }

        private fun showsSong(context: Context): Boolean {
            val manager = AppWidgetManager.getInstance(context) ?: return false
            return manager.getAppWidgetIds(ComponentName(context, MacWidget::class.java)).any { id ->
                sizes(manager.getAppWidgetOptions(id)).any { WidgetSize.pick(WidgetSize.MAC, it.width, it.height).song }
            }
        }

        /** Upright, then on its side. */
        private fun sizes(options: Bundle): List<SizeF> {
            fun dp(key: String) = options.getInt(key).toFloat()
            return listOf(
                SizeF(dp(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH), dp(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)),
                SizeF(dp(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH), dp(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)),
            )
        }

        internal fun draw(context: Context, manager: AppWidgetManager, ids: IntArray, spots: List<WidgetSize.Spot>) {
            if (ids.isEmpty()) return
            val content = content(context)
            for (id in ids) {
                val options = manager.getAppWidgetOptions(id)
                // One UI Home says so itself. It blurs the wallpaper behind a see-through colour, and no other launcher does.
                val glass = Build.VERSION.SDK_INT >= 31 && options.getBoolean("semIsWallpaperBlurSupported")
                manager.updateAppWidget(id, if (Build.VERSION.SDK_INT >= 31) {
                    RemoteViews(spots.associate { SizeF(it.width.toFloat(), it.height.toFloat()) to views(context, content, it.size, glass) })
                } else {
                    val (upright, side) = sizes(options).map { views(context, content, WidgetSize.pick(spots, it.width, it.height), glass) }
                    RemoteViews(side, upright)
                })
            }
        }

        internal fun home(context: Context): Intent = Intent(context, HomeActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)

        private fun percent(context: Context, level: Int): String =
            NumberFormat.getPercentInstance(context.resources.configuration.locales[0]).format(level / 100.0)

        private fun content(context: Context): Content {
            val store = Store(context)
            val state = Link.state as? Link.State.Connected
            val battery = store.macBattery(Link.state).takeIf { store.isPaired }      // while the Mac is away, what it had last
            val status = when {
                !store.isPaired -> context.getString(R.string.state_unpaired)
                state != null -> store.macBatteryLabel(state, includeName = false) ?: context.getString(R.string.state_connected)
                Link.resting -> context.getString(R.string.state_disconnected)
                else -> context.getString(R.string.state_waiting_mac)
            }
            // One short word where there is little room: a long one would break in the middle.
            val short = when {
                !store.isPaired -> context.getString(R.string.pair)
                state != null && battery != null -> percent(context, battery.level)
                state == null && Link.resting -> context.getString(R.string.state_offline)
                else -> status
            }
            return Content(
                name = state?.peerName ?: store.activeMac?.name ?: context.getString(R.string.app_name),
                status = status, short = short, battery = battery,
                connected = state != null, paired = store.isPaired, song = Link.macSong.takeIf { state != null },
            )
        }

        /**
         * For the launcher's list of widgets, never with the owner's own Mac. Android takes about two
         * an hour, so only after another language or an update, which can also drop those it had.
         */
        fun setPreviews(context: Context, store: Store) {
            if (Build.VERSION.SDK_INT < 35) return
            val key = "${BuildConfig.VERSION_CODE} ${context.resources.configuration.locales[0]}"
            val manager = AppWidgetManager.getInstance(context) ?: return
            val kept = manager.getInstalledProvidersForPackage(context.packageName, Process.myUserHandle()).all { it.generatedPreviewCategories != 0 }
            if (kept && store.widgetPreviews == key) return
            val sample = Content(
                "MacBook", percent(context, 80), percent(context, 80), Protocol.MacBattery(80, charging = false, onAC = false),
                connected = true, paired = true,
            )
            runCatching {
                listOf(MacWidget::class.java to WidgetSize.FULL, MacBatteryWidget::class.java to WidgetSize.RING_NAME).all { (provider, size) ->
                    manager.setWidgetPreview(
                        ComponentName(context, provider), AppWidgetProviderInfo.WIDGET_CATEGORY_HOME_SCREEN,
                        views(context, sample, size, glass = false),
                    )
                }
            }.onSuccess { if (it) store.widgetPreviews = key }.onFailure { Journal.i("widget previews refused: ${it.message}") }
        }

        /** An id the layout of [size] does not have is passed over by the launcher. */
        private fun views(context: Context, content: Content, size: WidgetSize, glass: Boolean) = RemoteViews(
            context.packageName,
            when (size) {
                WidgetSize.DOT, WidgetSize.RING, WidgetSize.DISC, WidgetSize.RING_NAME, WidgetSize.DISC_NAME -> R.layout.widget_mac_battery
                WidgetSize.LINE, WidgetSize.LINE_WIDE, WidgetSize.BAR -> R.layout.widget_mac_line
                WidgetSize.SQUARE, WidgetSize.SQUARE_SONG -> R.layout.widget_mac_square
                WidgetSize.LARGE -> R.layout.widget_mac_tall
                else -> R.layout.widget_mac
            },
        ).apply {
            fun show(id: Int, on: Boolean) = setViewVisibility(id, if (on) View.VISIBLE else View.GONE)
            fun open(id: Int, code: Int, intent: Intent) = setOnClickPendingIntent(
                id, PendingIntent.getActivity(context, code, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT),
            )
            val home = home(context)
            val control = Intent(home).setAction(HomeActivity.ACTION_CONTROL)

            open(android.R.id.background, 20, home)
            // By resource, so that dark and light follow without a redraw. The launcher rounds it.
            if (glass && Build.VERSION.SDK_INT >= 31) {
                setColor(android.R.id.background, "setBackgroundColor", R.color.widget_glass)
                for (id in intArrayOf(R.id.widget_song, R.id.widget_clip, R.id.widget_files, R.id.widget_control)) {
                    setInt(id, "setBackgroundResource", R.drawable.widget_action_glass)
                }
            }

            val song = content.song?.takeIf { size.song }
            // Without a song the tall one gives its room to the Mac.
            val roomy = size == WidgetSize.LARGE && song == null
            ring(context, content, size, if (roomy) 96 else size.ring)
            // A narrow one has room for the name or for why there is no level.
            val narrow = size.narrow && (content.paired || size != WidgetSize.BAR)      // unpaired, it has no buttons
            val alone = narrow && !content.connected
            val level = size == WidgetSize.SQUARE_LOW && !alone      // in the name's place, as its text is the larger one
            show(R.id.widget_name, !alone)
            show(R.id.widget_status, !level)
            setInt(R.id.widget_status, "setMaxLines", if (alone) 2 else 1)
            // Texts are set here, not left to the layout: the launcher reads that in the phone's language, not in AndroMac's own.
            setTextViewText(R.id.widget_name, if (level) content.short else content.name)
            setTextViewText(R.id.widget_status, if (narrow) content.short else content.status)
            if (size == WidgetSize.LARGE) {
                setTextViewTextSize(R.id.widget_name, TypedValue.COMPLEX_UNIT_SP, if (roomy) 24f else 20f)
                setTextViewTextSize(R.id.widget_status, TypedValue.COMPLEX_UNIT_SP, if (roomy) 17f else 15f)
                setTextViewTextSize(R.id.widget_song_title, TypedValue.COMPLEX_UNIT_SP, 16f)
                setTextViewTextSize(R.id.widget_song_artist, TypedValue.COMPLEX_UNIT_SP, 13f)
            } else if (size in LEVEL_FIRST && content.battery != null && content.connected) {
                setTextViewTextSize(if (level) R.id.widget_name else R.id.widget_status, TypedValue.COMPLEX_UNIT_SP, if (level) 20f else 22f)
            }

            show(R.id.widget_song, song != null)
            if (song != null) {
                setTextViewText(R.id.widget_song_title, song.title)
                setTextViewText(R.id.widget_song_artist, song.artist)
                show(R.id.widget_song_artist, song.artist.isNotEmpty())
                setImageViewResource(R.id.widget_play, if (song.playing) R.drawable.ic_pause else R.drawable.ic_play)
                show(R.id.widget_play, song.buttons)
                show(R.id.widget_next, song.buttons && !size.narrow)
                open(R.id.widget_song, 23, control)
                for ((id, key, label) in listOf(
                    Triple(R.id.widget_play, "play", R.string.control_play), Triple(R.id.widget_next, "next", R.string.control_next),
                )) {
                    setContentDescription(id, context.getString(label))
                    setOnClickPendingIntent(id, press(context, key))
                }
            }

            show(R.id.widget_actions, content.paired && size != WidgetSize.LINE && size != WidgetSize.LINE_WIDE)
            show(R.id.widget_control, !size.narrow || size == WidgetSize.BAR)
            open(R.id.widget_clip, 21, ClipHelperActivity.getIntent(context))
            open(R.id.widget_files, 22, Intent(home).setAction(HomeActivity.ACTION_PICK_FILES))
            open(R.id.widget_control, 23, control)
            for ((id, label, text) in listOf(
                Triple(R.id.widget_clip, R.id.widget_clip_label, R.string.sync_clipboard),
                Triple(R.id.widget_files, R.id.widget_files_label, R.string.home_files),
                Triple(R.id.widget_control, R.id.widget_control_label, R.string.widget_control),
            )) {
                setTextViewText(label, context.getString(text))
                show(label, size >= WidgetSize.FULL)
                setContentDescription(id, context.getString(if (id == R.id.widget_files) R.string.home_file else text))
                // Files wait for the Mac; the clipboard and the trackpad need it here.
                val on = content.connected || id == R.id.widget_files
                setBoolean(id, "setEnabled", on)
                // A widget may not set it on older versions, and one refused call blanks it all.
                if (Build.VERSION.SDK_INT >= 31) setFloat(id, "setAlpha", if (on) 1f else 0.45f)
            }
        }

        private fun RemoteViews.ring(context: Context, content: Content, size: WidgetSize, ring: Int) {
            fun show(id: Int, on: Boolean) = setViewVisibility(id, if (on) View.VISIBLE else View.GONE)
            val battery = content.battery
            val charging = content.connected && battery?.charging == true
            val low = battery != null && battery.level <= LOW && !battery.charging
            // Whole for a Mac without a battery, empty for one that is not there.
            setProgressBar(if (low) R.id.widget_ring_low else R.id.widget_ring, 100, battery?.level ?: if (content.connected) 100 else 0, false)
            show(R.id.widget_ring_low, low)
            show(R.id.widget_ring, !low)

            // With no text beside it the ring says the level itself.
            val bare = size <= WidgetSize.DISC
            show(R.id.widget_texts, !bare)
            show(R.id.widget_number, bare && battery != null)
            show(R.id.widget_icon, !bare || battery == null)
            show(R.id.widget_bolt, charging && size != WidgetSize.DOT)
            setImageViewResource(R.id.widget_icon, if (charging) R.drawable.ic_bolt else R.drawable.ic_laptop)
            setTextViewText(R.id.widget_level, battery?.let { percent(context, it.level) } ?: content.short)
            if (bare) setContentDescription(R.id.widget_ring_box, "${content.name}, ${content.status}")

            // Before Android 12 a widget cannot resize it, and the layout's own size stays.
            if (Build.VERSION.SDK_INT < 31) return
            for (id in intArrayOf(R.id.widget_icon, R.id.widget_ring, R.id.widget_ring_low, R.id.widget_number)) setFloat(id, "setAlpha", if (content.connected) 1f else 0.6f)
            fun square(id: Int, dp: Float) {
                setViewLayoutWidth(id, dp, TypedValue.COMPLEX_UNIT_DIP)
                setViewLayoutHeight(id, dp, TypedValue.COMPLEX_UNIT_DIP)
            }
            square(R.id.widget_ring_box, ring.toFloat())
            square(R.id.widget_icon, minOf(ring * 0.46f, 40f))
            square(R.id.widget_bolt, ring * 0.22f)
            // A picture of a battery, so in dp: the system's text size does not make the ring larger either.
            setTextViewTextSize(R.id.widget_level, TypedValue.COMPLEX_UNIT_DIP, ring * 0.25f)
        }
    }
}

/** The Mac's battery alone, as a ring, for a small place on the home screen. */
class MacBatteryWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        MacWidget.draw(context, manager, ids, WidgetSize.BATTERY)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        onUpdate(context, manager, intArrayOf(id))
}
