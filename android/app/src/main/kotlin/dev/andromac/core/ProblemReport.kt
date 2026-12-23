// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

/**
 * What a problem report may hold. It ends up on a public page, so everything that says who somebody
 * is or what they have is taken out. `ProblemReport.swift` has the same rules.
 */
object ProblemReport {

    private val rules = listOf(
        "“[^”\\n]*”" to "“…”",
        "(?i)\\b(?:https?|content|file)://\\S+" to "<link>",
        "(?<![\\w.])/(?:storage|sdcard|Users|home|Volumes|data/user)/[^\\n:]*" to "<path>",
        "[\\w.+-]+@[\\w-]+(?:\\.[\\w-]+)+" to "<email>",
        "(?i)(?<![\\w:])(?:[0-9a-f]{2}:){5}[0-9a-f]{2}(?![\\w:])" to "<mac address>",
        "(?i)(?<![\\w:])(?:(?:[0-9a-f]{1,4}:){7}[0-9a-f]{1,4}|(?=[0-9a-f:]*::)[0-9a-f:]{3,})(?:%\\w+)?(?![\\w:])" to "<ip>",
        "(?<![\\w.])(?:\\d{1,3}\\.){3}\\d{1,3}(?![\\w.]*\\d)" to "<ip>",
        "(?<!\\w)\\+\\d[\\d ()-]{7,}\\d" to "<number>",
        "(?<![\\w+/-])(?=[A-Za-z+/_-]*\\d)[A-Za-z0-9+/_-]{24,}={0,2}" to "<key>",
    ).map { (pattern, with) -> Regex(pattern) to with }

    /** [names]: this phone's and the Macs'. The longest goes first: "Ada's MacBook" before "Ada". */
    fun redacted(text: String, names: List<String>): String {
        // The rules first, or an address with a name in it is no longer one.
        val plain = rules.fold(text) { t, (pattern, with) -> pattern.replace(t, with) }
        return names.distinct().filter { it.length > 2 }.sortedByDescending { it.length }.fold(plain) { t, name ->
            Regex("(?<![\\p{L}\\p{N}])${Regex.escape(name)}(?![\\p{L}\\p{N}])", RegexOption.IGNORE_CASE).replace(t, "<name>")
        }
    }
}
