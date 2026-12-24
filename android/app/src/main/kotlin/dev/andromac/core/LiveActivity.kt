// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale
import kotlin.math.abs

/**
 * Something under way on the phone: a timer, a route, a delivery (PROTOCOL §5 `live`).
 * Android-free, so the rules about what is worth sending are unit-tested.
 */
data class LiveActivity(
    val id: String,
    val app: String,
    val pkg: String,
    val title: String = "",
    val text: String = "",
    /** The few characters Android puts in its own status bar chip. */
    val short: String = "",
    /** 0..100, or [INDETERMINATE]. */
    val progress: Int? = null,
    val timer: Timer? = null,
    val actions: List<Protocol.Action> = emptyList(),
    val call: Call? = null,
) {
    /** On the wire in lower case. */
    enum class Call { RINGING, ONGOING }

    /** [zero] is the wall-clock moment the count passes 0; [paused] is the value a stopped one shows. */
    data class Timer(val down: Boolean, val zero: Long = 0, val paused: Long? = null) {
        /** What it reads at [now]. The Mac counts on from there, so the two clocks need not agree. */
        fun value(now: Long): Long = paused ?: if (down) zero - now else now - zero

        /** A zero derived from the uptime clock moves by a few ms on every read. */
        fun same(other: Timer?): Boolean = other != null && down == other.down && paused == other.paused &&
            (paused != null || abs(zero - other.zero) < 1000)
    }

    /** Whether the Mac already shows exactly this. */
    fun same(other: LiveActivity?): Boolean = other != null && copy(timer = null) == other.copy(timer = null) &&
        (timer?.same(other.timer) ?: (other.timer == null))

    fun json(now: Long): JSONObject = JSONObject()
        .put("t", Protocol.T_LIVE)
        .put("id", id.take(Protocol.MAX_NOTIFICATION_ID))
        .put("app", app.take(Protocol.MAX_NOTIFICATION_ID))
        .put("pkg", pkg.take(Protocol.MAX_NOTIFICATION_ID))
        .apply {
            if (title.isNotEmpty()) put("title", title.take(MAX_TEXT))
            if (text.isNotEmpty()) put("text", text.take(MAX_TEXT))
            if (short.isNotEmpty()) put("short", short.take(MAX_SHORT))
            if (progress != null) put("progress", progress)
            if (timer != null) {
                put("timer", JSONObject().put("ms", timer.value(now)).put("down", timer.down)
                    .apply { if (timer.paused != null) put("paused", true) })
            }
            if (call != null) put("call", call.name.lowercase(Locale.ROOT))
            if (actions.isNotEmpty()) put("actions", JSONArray(actions.map { it.json() }))
        }

    companion object {
        const val INDETERMINATE = -1
        const val MAX_TEXT = 200
        const val MAX_SHORT = 24

        /** An app may redraw its progress many times a second; the radio wakes this often at most for that. */
        const val MIN_GAP_MS = 2000L
        const val COALESCE_MS = 100L
        const val PRESSED_MS = 40L

        fun percent(value: Int, max: Int, indeterminate: Boolean): Int? = when {
            indeterminate -> INDETERMINATE
            max <= 0 -> null
            else -> (value.toLong().coerceIn(0, max.toLong()) * 100 / max).toInt()
        }

        /** "4:09", "1:02:03" or a stopwatch's "04:09.52" in milliseconds, in any script's digits; null for anything else. */
        fun millis(clock: String): Long? {
            // The Mac counts in whole seconds: the hundredths go.
            val parts = clock.trim().split('.', ',', '\u066B', limit = 2).first().split(':').map { it.toIntOrNull()?.takeIf { n -> n >= 0 } ?: return null }
            if (parts.size !in 2..3) return null
            return parts.fold(0L) { total, part -> total * 60 + part } * 1000
        }

        /** How long an update waits, given when this activity was last sent; 0 once someone paused, resumed or changed it. */
        fun wait(lastSent: Long?, now: Long): Long = when (lastSent) {
            null -> COALESCE_MS
            0L -> PRESSED_MS
            else -> (lastSent + MIN_GAP_MS - now).coerceIn(COALESCE_MS, MIN_GAP_MS)
        }
    }
}
