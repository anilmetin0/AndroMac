// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import java.io.File
import java.time.Instant
import java.time.temporal.ChronoUnit

/**
 * A log that outlives a restart: two files of at most [limit] bytes, the older one replaced when the
 * newer is full. `LogFile.swift` works the same.
 */
class LogFile(folder: File, private val limit: Long = 256_000) {
    private val now = File(folder, "AndroMac.log")
    private val before = File(folder, "AndroMac.old.log")

    @Synchronized
    fun add(line: String, at: Instant = Instant.now()) {
        runCatching {
            val data = "${at.truncatedTo(ChronoUnit.SECONDS)} $line\n".toByteArray()
            if (now.length() + data.size > limit) { before.delete(); now.renameTo(before) }
            now.appendBytes(data)
        }
    }

    /** Everything kept, the oldest line first. */
    @Synchronized
    fun text(): String = listOf(before, now).joinToString("") { file -> runCatching { file.readText() }.getOrDefault("") }
}
