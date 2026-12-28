// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import android.provider.Settings
import dev.andromac.core.Journal
import dev.andromac.core.Link
import dev.andromac.core.ProblemReport
import dev.andromac.core.SharedSetting
import dev.andromac.core.Store
import dev.andromac.ui.setup.Permission
import java.time.Instant

/** The phone's half of a problem report: for the file saved here, and for the Mac's when it asks (PROTOCOL §5 `report`). */
object PhoneReport {
    val SYSTEM = "${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE}"

    fun text(context: Context, version: String): String {
        val store = Store(context)
        // A phone nobody has named goes by its model, which the report needs.
        val phone = Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME)?.takeIf { it !in Build.MODEL }
        val names = store.savedMacs.map { it.name } + listOfNotNull(phone, store.pairedName)
        val (on, off) = SharedSetting.entries.partition { store.shared(it).on }
        return ProblemReport.redacted(buildString {
            appendLine("## Phone")
            appendLine("AndroMac for Android $version")
            appendLine("$SYSTEM (API ${Build.VERSION.SDK_INT}, patch ${Build.VERSION.SECURITY_PATCH})")
            // Only which state: the rest names the Mac and, while pairing, holds the code.
            appendLine("Link: ${Link.state.toString().substringBefore('(')}${if (Link.isRemote) ", from outside" else ""}")
            appendLine("On: ${on.joinToString { it.wire }}")
            appendLine("Off: ${off.joinToString { it.wire }.ifEmpty { "none" }}")
            appendLine("Missing permissions: ${Permission.missing(context).joinToString { it.name }.ifEmpty { "none" }}")
            appendLine()
            appendLine("## Phone: why AndroMac last stopped")
            appendLine(exits(context).ifEmpty { "not known" })
            appendLine()
            appendLine("## Phone: log (UTC)")
            append(Journal.text.takeLast(300_000).ifEmpty { "empty\n" })
        }, names)
    }

    /** Android's own record of it: closed for memory, by the user, by a crash. */
    private fun exits(context: Context): String {
        if (Build.VERSION.SDK_INT < 30) return ""
        val list = runCatching { context.getSystemService(ActivityManager::class.java).getHistoricalProcessExitReasons(null, 0, 8) }.getOrNull().orEmpty()
        return list.joinToString("\n") { "${Instant.ofEpochMilli(it.timestamp)} ${reason(it.reason)}${it.description?.let { d -> ": ${d.take(160)}" }.orEmpty()}" }
    }

    private fun reason(code: Int) = when (code) {
        ApplicationExitInfo.REASON_CRASH -> "crash"
        ApplicationExitInfo.REASON_CRASH_NATIVE -> "native crash"
        ApplicationExitInfo.REASON_ANR -> "not responding"
        ApplicationExitInfo.REASON_LOW_MEMORY -> "low memory"
        ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "used too much"
        ApplicationExitInfo.REASON_USER_REQUESTED -> "stopped by the user or an update"
        ApplicationExitInfo.REASON_USER_STOPPED -> "user switched"
        ApplicationExitInfo.REASON_PERMISSION_CHANGE -> "permission changed"
        ApplicationExitInfo.REASON_SIGNALED -> "killed"
        ApplicationExitInfo.REASON_DEPENDENCY_DIED -> "a dependency died"
        ApplicationExitInfo.REASON_EXIT_SELF -> "quit by itself"
        ApplicationExitInfo.REASON_PACKAGE_UPDATED -> "updated"
        else -> "reason $code"
    }
}
