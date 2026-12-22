// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.content.Context
import android.content.Intent
import dev.andromac.core.Link
import dev.andromac.core.Protocol

/**
 * The apps the launcher shows, for the Mac's Apps page, where a click opens one in a window
 * (PROTOCOL §5 `apps_request`). Sent only when the Mac asks, and never stored.
 */
object LauncherApps {

    /** On a worker: every label is read from its app's own resources, a second or so for a full phone. */
    fun send(ctx: Context) {
        val app = ctx.applicationContext
        Thread {
            val pm = app.packageManager
            val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
            Link.send(Protocol.launcherApps(
                pm.queryIntentActivities(launcher, 0)
                    .distinctBy { it.activityInfo.packageName }
                    .filter { it.activityInfo.packageName != app.packageName }
                    .map { Protocol.AppLabel(it.activityInfo.packageName, it.loadLabel(pm).toString()) }
            ))
        }.start()
    }
}
