// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import java.util.concurrent.CopyOnWriteArrayList

/**
 * The last [MAX] texts sent to and received from the Mac, newest first, for the history screen.
 *
 * Memory only: nothing is written to disk and it is gone with the process. Clips marked
 * sensitive on the phone never enter it ([ClipboardBridge.sendText]). The wire carries no such mark
 * for incoming text; the Mac holds back concealed clips by default.
 */
object ClipHistory {

    class Entry(val id: Long, val text: String, val fromMac: Boolean, val time: Long)

    private const val MAX = 20
    private val entries = ArrayDeque<Entry>()
    private var nextId = 0L
    private var preview: Lazy<String>? = null
    private val listeners = CopyOnWriteArrayList<() -> Unit>()

    /** The same text again moves to the top instead of filling the list with copies. */
    fun add(text: String, fromMac: Boolean) {
        synchronized(entries) {
            entries.removeAll { it.text == text }
            entries.addFirst(Entry(++nextId, text, fromMac, System.currentTimeMillis()))
            preview = previewOf(text)
            while (entries.size > MAX) entries.removeLast()
        }
        listeners.forEach { val _ = runCatching { it() } }
    }

    // Read a snapshot under the lock, then scan only once and outside the history lock.
    fun latestPreview(): String? = synchronized(entries) { preview }?.value

    fun list(): List<Entry> = synchronized(entries) { entries.toList() }

    fun remove(id: Long) {
        synchronized(entries) {
            entries.removeAll { it.id == id }
            preview = entries.firstOrNull()?.let { previewOf(it.text) }
        }
        listeners.forEach { val _ = runCatching { it() } }
    }

    private fun previewOf(text: String) = lazy { text.lineSequence().first() }

    fun clear() {
        synchronized(entries) {
            entries.clear()
            preview = null
        }
        listeners.forEach { val _ = runCatching { it() } }
    }

    fun addListener(l: () -> Unit) { listeners += l }
    fun removeListener(l: () -> Unit) { listeners -= l }
}
