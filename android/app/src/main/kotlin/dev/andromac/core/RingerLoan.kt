// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

/**
 * The ringer while the Mac has it silenced for the length of a call there: [before] goes back if the
 * link stays gone, unless the phone is no longer on [set]. Values are `AudioManager.RINGER_MODE_*`.
 */
data class RingerLoan(val before: Int, val set: Int) {
    companion object {
        /** After the Mac set [set] with the ringer on [now]. A second call does not take the first one's silence for the owner's. */
        fun after(loan: RingerLoan?, now: Int, set: Int, temporary: Boolean): RingerLoan? =
            if (!temporary) null else RingerLoan(if (now == loan?.set) loan.before else now, set)
    }
}
