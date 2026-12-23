// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Store
import dev.andromac.ui.ClipHelperActivity
import dev.andromac.ui.HomeActivity
import dev.andromac.ui.MacControlActivity

/**
 * The home screen widget: the Mac, its battery, and the three things done from here most. It has
 * no timer of its own; [dev.andromac.net.LinkService] redraws it when the link changes.
 */
class MacWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        manager.updateAppWidget(ids, views(context))
    }

    companion object {
        fun update(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(context, MacWidget::class.java))
            if (ids.isNotEmpty()) manager.updateAppWidget(ids, views(context))
            MacBatteryWidget.update(context, manager)
        }

        fun home(context: Context): Intent = Intent(context, HomeActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)

        fun status(context: Context, store: Store): String {
            val state = Link.state as? Link.State.Connected
            return when {
                !store.isPaired -> context.getString(R.string.state_unpaired)
                state != null -> store.macBatteryLabel(state, includeName = false) ?: context.getString(R.string.state_connected)
                Link.restLeft > 0 -> context.getString(R.string.state_disconnected)
                else -> context.getString(R.string.state_waiting_mac)
            }
        }

        private fun views(context: Context): RemoteViews {
            val store = Store(context)
            val state = Link.state as? Link.State.Connected
            fun open(code: Int, intent: Intent) =
                PendingIntent.getActivity(context, code, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val home = home(context)
            return RemoteViews(context.packageName, R.layout.widget_mac).apply {
                setTextViewText(R.id.widget_name, state?.peerName ?: store.activeMac?.name ?: context.getString(R.string.app_name))
                setTextViewText(R.id.widget_status, status(context, store))
                // Set here, not left to the layout: the launcher reads that in the phone's language, not in AndroMac's own.
                setTextViewText(R.id.widget_clip_label, context.getString(R.string.sync_clipboard))
                setTextViewText(R.id.widget_files_label, context.getString(R.string.home_files))
                setTextViewText(R.id.widget_control_label, context.getString(R.string.widget_control))
                setOnClickPendingIntent(android.R.id.background, open(20, home))
                setOnClickPendingIntent(R.id.widget_clip, open(21, ClipHelperActivity.getIntent(context)))
                setOnClickPendingIntent(R.id.widget_files, open(22, Intent(home).setAction(HomeActivity.ACTION_PICK_FILES)))
                setOnClickPendingIntent(R.id.widget_control, open(23, Intent(context, MacControlActivity::class.java)))
                // Files wait for the Mac; the clipboard and the trackpad need it here.
                setViewVisibility(R.id.widget_actions, if (store.isPaired) View.VISIBLE else View.GONE)
                for (id in intArrayOf(R.id.widget_clip, R.id.widget_control)) {
                    setBoolean(id, "setEnabled", state != null)
                    // A widget may not set it on older versions, and one refused call blanks it all.
                    if (Build.VERSION.SDK_INT >= 31) setFloat(id, "setAlpha", if (state != null) 1f else 0.45f)
                }
            }
        }
    }
}

/** The Mac's battery alone, as a ring, for a small place on the home screen. */
class MacBatteryWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        manager.updateAppWidget(ids, views(context))
    }

    companion object {
        fun update(context: Context, manager: AppWidgetManager) {
            val ids = manager.getAppWidgetIds(ComponentName(context, MacBatteryWidget::class.java))
            if (ids.isNotEmpty()) manager.updateAppWidget(ids, views(context))
        }

        private fun views(context: Context): RemoteViews {
            val store = Store(context)
            val state = Link.state as? Link.State.Connected
            val level = state?.macBattery?.takeIf { store.showMacBattery }?.level
            return RemoteViews(context.packageName, R.layout.widget_mac_battery).apply {
                setProgressBar(R.id.widget_ring, 100, level ?: 0, false)
                setTextViewText(R.id.widget_status, MacWidget.status(context, store))
                setTextViewText(R.id.widget_name, state?.peerName ?: store.activeMac?.name ?: context.getString(R.string.app_name))
                setOnClickPendingIntent(
                    android.R.id.background,
                    PendingIntent.getActivity(context, 24, MacWidget.home(context), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT),
                )
            }
        }
    }
}
