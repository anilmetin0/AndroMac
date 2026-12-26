// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Bundle
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.Store
import org.json.JSONObject

/** Says on the phone that the Mac shows its screen, and ends that from here (PROTOCOL.md, `mirror`). */
object MirrorNotice {

    /** [shows] is the most private thing open there; anything unknown, or nothing, takes the notice away. */
    fun show(ctx: Context, shows: String) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val title = when (shows) {
            "mic" -> R.string.mirror_mic
            "screen" -> R.string.mirror_screen
            "app" -> R.string.mirror_app
            "sound" -> R.string.mirror_sound
            else -> return nm.cancel(NOTIF_ID)
        }
        val store = Store(ctx)
        if (!store.shownOnMac) store.shownOnMac = true
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, ctx.getString(R.string.mirror_channel), NotificationManager.IMPORTANCE_DEFAULT).apply {
                // Among the ones that matter, but without a sound.
                setSound(null, null)
                setShowBadge(false)
            }
        )
        val stop = PendingIntent.getBroadcast(
            ctx, REQ_STOP, Intent(ctx, MirrorStopReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        nm.notify(
            NOTIF_ID,
            Notification.Builder(ctx, CHANNEL)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(ctx.getString(title))
                .setContentText(store.pairedName)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                // Android 16+: also in the status bar, as while Android itself shares the screen.
                .addExtras(Bundle().apply { putBoolean(Notification.EXTRA_REQUEST_PROMOTED_ONGOING, true) })
                .addAction(Notification.Action.Builder(null as Icon?, ctx.getString(R.string.mirror_stop), stop).build())
                .build()
        )
    }

    private const val CHANNEL = "mirror"
    private const val NOTIF_ID = 14
    private const val REQ_STOP = 14
}

/** "Stop": the Mac closes everything it shows of this phone and answers with an empty `mirror`. */
class MirrorStopReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Link.send(JSONObject().put("t", Protocol.T_MIRROR))
    }
}
