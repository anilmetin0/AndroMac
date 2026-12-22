// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

/**
 * The excerpt the share-sheet confirmation shows ([dev.andromac.ui.ShareActivity]): enough to
 * recognise the text, short enough for a dialog. Pure Kotlin, tested in `:vectors:test`.
 */
object SharePreview {

    const val MAX = 280

    /** Trimmed, at most [max] characters plus `…`, never cutting a surrogate pair in half. */
    fun of(text: String, max: Int = MAX): String {
        val start = text.indexOfFirst { !it.isWhitespace() }
        if (start < 0) return ""
        val end = text.indexOfLast { !it.isWhitespace() } + 1
        if (end - start <= max) return text.substring(start, end)
        val cut = start + max
        val limit = if (Character.isHighSurrogate(text[cut - 1])) cut - 1 else cut
        return text.substring(start, limit).trimEnd() + "…"
    }
}
