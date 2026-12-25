// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

/**
 * Which of the signs of a copy is worth reading the clipboard for. One copy can give four: the tap
 * on Copy, the app's own "Copied" toast, SystemUI's, and Android's word that a reader of the system's
 * own took the copy. Reading takes focus for a moment, so it is done once per copy, and at the first
 * sign: toasts share one queue, and SystemUI's came up to 9 s after the app's on a Galaxy S24.
 */
class CopySignals {

    enum class Sign { TAP, APP_TOAST, SYSTEM_TOAST, READER_TOAST }

    /** Forever ago, so the first seconds after a restart are not taken for one of these. */
    private var lastRead = -QUIET_MS

    /** A toast that follows every write here: skipped once for the Mac's text, and once for a copy already read. */
    private class Echo {
        var skipUntil = -QUIET_MS
        private var macFor = 0L

        fun repeats(now: Long, macWroteAt: Long): Boolean {
            if (macWroteAt != 0L && macWroteAt != macFor && now - macWroteAt < QUIET_MS) {
                macFor = macWroteAt
                return true
            }
            // One toast per copy: a second copy a few seconds later is read too.
            if (now < skipUntil) {
                skipUntil = now
                return true
            }
            return false
        }
    }
    private val system = Echo()
    private val reader = Echo()

    /** This phone's SystemUI announces each clipboard write with a toast, whichever app made it. */
    private var systemAnnounces = false

    /** Whether to read now. [macWroteAt] is when the Mac's text was last written here, 0 for not lately. */
    fun shouldRead(sign: Sign, now: Long, macWroteAt: Long): Boolean {
        when (sign) {
            Sign.TAP -> {
                system.skipUntil = now + QUIET_MS
                reader.skipUntil = now + QUIET_MS
            }
            Sign.READER_TOAST -> {
                if (reader.repeats(now, macWroteAt)) return false
                // SystemUI's own waits in the queue behind this one.
                system.skipUntil = now + QUIET_MS
            }
            Sign.SYSTEM_TOAST -> {
                systemAnnounces = true
                if (system.repeats(now, macWroteAt)) return false
            }
            Sign.APP_TOAST -> {
                if (now - lastRead < QUIET_MS) return false       // the same copy, said again
                if (systemAnnounces) system.skipUntil = now + QUIET_MS
                reader.skipUntil = now + QUIET_MS
            }
        }
        lastRead = now
        return true
    }

    /** The read found nothing new: the app had not written its copy yet, so the next toast counts. */
    fun foundNothing() {
        system.skipUntil = -QUIET_MS
        reader.skipUntil = -QUIET_MS
    }

    private companion object {
        const val QUIET_MS = 8_000L
    }
}
