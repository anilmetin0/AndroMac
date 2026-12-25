// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.content.Context
import android.content.Intent
import android.os.LocaleList
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.ui.setup.Permission

/**
 * The apps the launcher shows, for the Mac's Apps page, where a click opens one in a window
 * (PROTOCOL §5 `apps_request`). Sent only when the Mac asks, and kept in memory only.
 */
object LauncherApps {

    private var known: List<Protocol.AppLabel>? = null
    private var locales: LocaleList? = null
    private var sequence = 0

    /** The Mac that asked before the list may be read. */
    @Volatile private var owedTo: ByteArray? = null

    /** Answers the Mac once notification access is granted: its disclosure is where the user is told of this list. */
    fun send(ctx: Context) {
        val app = ctx.applicationContext
        val allowed = Permission.NOTIFICATION_ACCESS.granted(app)
        owedTo = if (allowed) null else Link.macKey
        if (!allowed) return
        Thread { Link.send(Protocol.launcherApps(list(app))) }.start()
    }

    /** Notification access was just granted, or the listener came back. */
    fun allowed(ctx: Context) {
        if (owedTo?.contentEquals(Link.macKey) == true) send(ctx)
    }

    /**
     * On a worker: every label is read from its app's own resources, which opens every APK on the phone
     * (a second or so, and over 200 MB mapped meanwhile). So it is read again only after an app or the
     * language has changed.
     */
    @Synchronized
    private fun list(app: Context): List<Protocol.AppLabel> {
        val pm = app.packageManager
        // Asked before the apps are read, so a change in between is caught the next time.
        val changed = pm.getChangedPackages(sequence)
        val language = app.resources.configuration.locales
        known?.let { if (changed == null && language == locales) return it }
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(launcher, 0)
            .distinctBy { it.activityInfo.packageName }
            .filter { it.activityInfo.packageName != app.packageName }
            .map { Protocol.AppLabel(it.activityInfo.packageName, it.loadLabel(pm).toString()) }
            .also {
                known = it
                locales = language
                changed?.let { c -> sequence = c.sequenceNumber }
            }
    }
}
