// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.app.Activity
import android.content.Context
import android.text.format.DateUtils
import dev.andromac.R
import dev.andromac.core.Store

/** Text helpers the settings screens share. */

/** The same summary on both screens: "12 apps · 3 restricted". */
fun Store.appFilterSummary(activity: Activity): String {
    val total = seenAppCount
    val limited = appModes.count { it.value != Store.MODE_FULL }
    return when {
        total == 0 -> activity.getString(R.string.apps_summary_empty)
        limited == 0 -> activity.resources.getQuantityString(R.plurals.apps_summary, total, total)
        else -> activity.getString(R.string.apps_summary_limited, total, limited)
    }
}

/**
 * "1.0.0 (12 · abc1234)" — the same value at the bottom of the main screen and in the help
 * diagnostics. The version is the first thing asked for in a bug report; the user should not
 * have to go digging in system Settings for it. The commit comes from the build (it reads
 * "local" outside CI) and turns a screenshot into an exact revision.
 */
fun Context.versionLabel(): String = runCatching {
    val pm = packageManager
    val info = if (android.os.Build.VERSION.SDK_INT >= 33) {
        pm.getPackageInfo(packageName, android.content.pm.PackageManager.PackageInfoFlags.of(0))
    } else {
        @Suppress("DEPRECATION") pm.getPackageInfo(packageName, 0)
    }
    "${info.versionName} (${info.longVersionCode} · ${getString(R.string.build_commit)})"
}.getOrDefault("")

/** "5 minutes ago", or "just now" under a minute, where the platform says "0 minutes ago". */
fun Context.ago(time: Long, now: Long = System.currentTimeMillis()): CharSequence =
    if (now - time < DateUtils.MINUTE_IN_MILLIS) getString(R.string.just_now)
    else DateUtils.getRelativeTimeSpanString(time, now, DateUtils.MINUTE_IN_MILLIS)
