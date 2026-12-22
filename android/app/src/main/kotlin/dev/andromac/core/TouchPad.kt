// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import java.text.BreakIterator
import kotlin.math.hypot

/**
 * Turns one gesture on the phone's glass into what a trackpad does. No Android types, so the rules
 * can be tested: positions are in dp, times in ms.
 */
class TouchPad(private val out: Out) {

    interface Out {
        fun move(dx: Float, dy: Float)
        fun scroll(dx: Float, dy: Float)
        fun click(right: Boolean)
        /** The button held down, for dragging, or let go. */
        fun hold(down: Boolean)
    }

    private var fingers = 0
    private var began = 0L
    private var travelled = 0f
    private var tappedAt = Long.MIN_VALUE / 2
    private var again = false       // this touch came right after a tap: moving it drags
    private var held = false

    /** The first finger came down. */
    fun down(time: Long) {
        fingers = 1
        began = time
        travelled = 0f
        again = time - tappedAt < AGAIN_MS
    }

    /** [count] fingers moved by the same [dx], [dy] on average since the last call. */
    fun moved(count: Int, dx: Float, dy: Float) {
        fingers = maxOf(fingers, count)
        travelled += hypot(dx, dy)
        if (travelled < SLOP) return
        when {
            // A finger lifted first out of a scroll must not throw the pointer.
            fingers >= 2 -> if (count >= 2) out.scroll(dx * SCROLL, dy * SCROLL)
            else -> {
                if (again && !held) { held = true; out.hold(true) }
                val gain = (1f + hypot(dx, dy) * 0.12f).coerceAtMost(3f)      // slow is exact, fast crosses the screen
                out.move(dx * gain, dy * gain)
            }
        }
    }

    /** The last finger went up. */
    fun up(time: Long) {
        if (held) { release(); return }
        if (travelled < SLOP && time - began < TAP_MS) {
            out.click(right = fingers >= 2)
            if (fingers == 1) tappedAt = time
        }
    }

    /** However the gesture ends, taken away or with the page: never leave the Mac's button down. */
    fun release() {
        if (held) out.hold(false)
        held = false
    }

    private companion object {
        const val SLOP = 6f
        const val TAP_MS = 250L
        const val AGAIN_MS = 250L
        const val SCROLL = 1.6f
    }
}

/**
 * What turns the text that was typed into the text that is in the field now: how often the Mac
 * presses Delete, then the text. Delete there takes away a whole character as it is seen, a flag or
 * an emoji with its skin tone too, so nothing is cut inside one.
 */
fun typed(old: String, new: String): Pair<Int, String> {
    val inOld = BreakIterator.getCharacterInstance().apply { setText(old) }
    val inNew = BreakIterator.getCharacterInstance().apply { setText(new) }
    var same = old.commonPrefixWith(new).length
    while (same > 0 && !(inOld.isBoundary(same) && inNew.isBoundary(same))) same--
    var delete = 0
    var at = same
    while (at < old.length) { at = inOld.following(at); delete++ }
    return delete to new.substring(same)
}

/** The Mac refuses more than [most] of either in one message. */
fun inParts(change: Pair<Int, String>, most: Int = 2000): List<Pair<Int, String>> = buildList {
    var (delete, text) = change
    while (delete > 0 || text.isNotEmpty()) {
        val now = minOf(delete, most)
        delete -= now
        var length = if (delete > 0) 0 else minOf(text.length, most)
        if (length in 1..<text.length && text[length - 1].isHighSurrogate()) length--
        add(now to text.take(length))
        text = text.drop(length)
    }
}
