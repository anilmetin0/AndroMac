// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import android.content.Context
import android.util.Log

/**
 * What AndroMac did and what went wrong, for a problem report. Kept on this phone only, without
 * names, addresses or content, also after a restart.
 */
object Journal {
    @Volatile private var file: LogFile? = null

    fun open(context: Context) {
        file = LogFile(context.noBackupFilesDir)
        val next = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, e ->
            w("crashed on ${thread.name}", e, frames = 40)
            next?.uncaughtException(thread, e)
        }
    }

    val text: String get() = file?.text().orEmpty()

    fun i(line: String) {
        Log.i(Link.TAG, line)
        keep(line)
    }

    fun w(line: String, e: Throwable? = null, frames: Int = 8) {
        Log.w(Link.TAG, line, e)
        keep(if (e == null) line else line + "\n" + e.stackTraceToString().lineSequence().take(frames).joinToString("\n") { "    $it" })
    }

    private fun keep(line: String) { file?.add(ProblemReport.redacted(line, emptyList())) }
}
