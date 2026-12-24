// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

/**
 * The Android-free half of the Calls page (PROTOCOL §5 `calls_*`): limits, and how provider rows
 * become recent calls and contacts. Kept apart from feature/CallBridge.kt so the JVM `vectors`
 * module can test it. The states are Messages' own ([Sms.STATE_OK] and the others).
 */
object CallBook {
    const val MAX_CALLS = 200
    const val MAX_CONTACTS = 5_000
    const val MAX_NUMBERS = 8
    const val MAX_NAME = 64
    const val MAX_NUMBER = 32
    const val MAX_LABEL = 24

    const val LIST_LOG = "log"
    const val LIST_CONTACTS = "contacts"

    const val KIND_IN = "in"
    const val KIND_OUT = "out"
    const val KIND_MISSED = "missed"
    const val KIND_DECLINED = "declined"

    /** Keys, numbers and punctuation of one entry, on top of its strings. */
    private const val ENTRY_OVERHEAD = 96

    data class Call(val number: String, val name: String?, val ts: Long, val seconds: Long, val kind: String)
    data class Number(val number: String, val label: String?)
    data class Contact(val name: String, val starred: Boolean, val numbers: List<Number>)

    /** `CallLog.Calls.TYPE`, by its numbers because that class is Android-only. Null: not shown. */
    fun kind(type: Int): String? = when (type) {
        1, 7 -> KIND_IN             // incoming, answered on another device
        2 -> KIND_OUT
        3 -> KIND_MISSED
        5 -> KIND_DECLINED
        else -> null                // voicemail and blocked calls
    }

    /** Rows newest first; [add] returns false once the list is full. */
    class CallCollector {
        private val list = ArrayList<Call>()
        private var bytes = 0

        fun add(number: String?, name: String?, ts: Long, seconds: Long, type: Int): Boolean {
            val kind = kind(type) ?: return true
            val call = Call(
                Sms.clip(number.orEmpty(), MAX_NUMBER), name?.takeIf { it.isNotBlank() }?.let { Sms.clip(it, MAX_NAME) },
                ts, seconds.coerceAtLeast(0), kind,
            )
            bytes += ENTRY_OVERHEAD + Sms.wireSize(call.number) + Sms.wireSize(call.name.orEmpty())
            if (bytes > Sms.MAX_PAYLOAD) return false
            list += call
            return list.size < MAX_CALLS
        }

        fun calls(): List<Call> = list
    }

    /** One row per number, in the order the contacts are shown; the rows of a contact become one entry. */
    class ContactCollector {
        private class Entry(val name: String, val starred: Boolean, val numbers: LinkedHashMap<String, Number> = LinkedHashMap())

        private val entries = LinkedHashMap<Long, Entry>()
        private var bytes = 0

        fun add(id: Long, name: String?, starred: Boolean, number: String?, label: String?): Boolean {
            if (name.isNullOrBlank() || number.isNullOrBlank()) return true
            val known = entries[id]
            if (known == null && entries.size >= MAX_CONTACTS) return false
            if ((known?.numbers?.size ?: 0) >= MAX_NUMBERS) return true
            // Accounts repeat a contact's number with other spacing.
            val key = number.filter { it.isDigit() || it == '+' }
            if (key.isEmpty() || known?.numbers?.containsKey(key) == true) return true
            val entry = known ?: Entry(Sms.clip(name, MAX_NAME), starred)
            val kept = Number(Sms.clip(number, MAX_NUMBER), label?.takeIf { it.isNotBlank() }?.let { Sms.clip(it, MAX_LABEL) })
            bytes += ENTRY_OVERHEAD + Sms.wireSize(kept.number) + Sms.wireSize(kept.label.orEmpty()) +
                if (known == null) Sms.wireSize(entry.name) else 0
            if (bytes > Sms.MAX_PAYLOAD) return false
            entry.numbers[key] = kept
            entries[id] = entry
            return true
        }

        fun contacts(): List<Contact> = entries.values.map { Contact(it.name, it.starred, it.numbers.values.toList()) }
    }
}
