// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.app.Activity
import android.content.Intent
import android.os.Build
import dev.andromac.R
import dev.andromac.core.Link

/**
 * Shares a plain-text report for a bug: the versions, the link state, the missing permissions and
 * the app's own recent log lines. Android lets an app read only its own log, so nothing of other
 * apps is in it. Sent as text through the share sheet, so the user sees and picks where it goes.
 */
object BugReport {
    /** Keeps the text well under the share intent's size limit. */
    private const val LINES = 1500

    fun share(activity: Activity) {
        Thread {
            val log = runCatching {
                val p = ProcessBuilder("logcat", "-d", "-v", "time", "-t", LINES.toString()).redirectErrorStream(true).start()
                p.inputStream.bufferedReader().readText()
            }.getOrElse { "log unavailable: ${it.message}" }
            val text = buildString {
                appendLine("AndroMac ${activity.versionLabel()}")
                appendLine("Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT}) · ${Build.MANUFACTURER} ${Build.MODEL}")
                // Only which state: the rest names the Mac and, while pairing, holds the code.
                appendLine("Link: ${Link.state.toString().substringBefore('(')}")
                appendLine("Missing permissions: ${Permission.missing(activity).joinToString { it.name }.ifEmpty { "none" }}")
                appendLine()
                append(log)
            }
            activity.runOnUiThread {
                val send = Intent(Intent.ACTION_SEND)
                    .setType("text/plain")
                    .putExtra(Intent.EXTRA_SUBJECT, "AndroMac bug report")
                    .putExtra(Intent.EXTRA_TEXT, text)
                activity.startActivity(Intent.createChooser(send, activity.getString(R.string.settings_bug_report)))
            }
        }.start()
    }
}
