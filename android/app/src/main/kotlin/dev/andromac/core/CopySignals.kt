// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

/**
 * Which of the signs of a copy is worth reading the clipboard for. One copy can give three: the tap
 * on Copy, the app's own "Copied" toast and SystemUI's. Reading takes focus for a moment, so it is
 * done once per copy, and at the first sign: toasts share one queue, and SystemUI's came up to 9 s
 * after the app's on a Galaxy S24.
 */
class CopySignals {

    enum class Sign { TAP, APP_TOAST, SYSTEM_TOAST }

    /** Forever ago, so the first seconds after a restart are not taken for one of these. */
    private var lastRead = -QUIET_MS

    /** SystemUI's toast for a copy already read is skipped until then. */
    private var skipToastUntil = -QUIET_MS

    /** This phone's SystemUI announces each clipboard write with a toast, whichever app made it. */
    private var systemAnnounces = false

    /** Whether to read now. [macWroteAt] is when the Mac's text was last written here, 0 for not lately. */
    fun shouldRead(sign: Sign, now: Long, macWroteAt: Long): Boolean {
        when (sign) {
            Sign.TAP -> skipToastUntil = now + QUIET_MS
            Sign.SYSTEM_TOAST -> {
                systemAnnounces = true
                // The Mac's text gets the same toast as a copy.
                if (macWroteAt != 0L && macWroteAt != macToastFor && now - macWroteAt < QUIET_MS) {
                    macToastFor = macWroteAt
                    return false
                }
                // One toast per copy: a second copy a few seconds later is read too.
                if (now < skipToastUntil) {
                    skipToastUntil = now
                    return false
                }
            }
            Sign.APP_TOAST -> {
                if (now - lastRead < QUIET_MS) return false       // the same copy, said again
                if (systemAnnounces) skipToastUntil = now + QUIET_MS
            }
        }
        lastRead = now
        return true
    }

    /** The Mac's text whose toast has been seen: the next one is a copy made here. */
    private var macToastFor = 0L

    /** The read found nothing new: the app had not written its copy yet, so the next toast counts. */
    fun foundNothing() { skipToastUntil = -QUIET_MS }

    private companion object {
        const val QUIET_MS = 8_000L
    }
}
