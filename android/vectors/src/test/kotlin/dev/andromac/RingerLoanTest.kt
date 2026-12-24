// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.RingerLoan
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class RingerLoanTest {
    private val silent = 0
    private val vibrate = 1
    private val normal = 2

    @Test fun onlyATemporarySilenceIsGivenBack() {
        assertEquals(RingerLoan(normal, silent), RingerLoan.after(null, normal, silent, temporary = true))
        assertNull(RingerLoan.after(null, normal, silent, temporary = false))
        // The Mac gave it back itself, or its user picked another mode there.
        assertNull(RingerLoan.after(RingerLoan(normal, silent), silent, normal, temporary = false))
    }

    @Test fun aSecondCallKeepsWhatTheFirstOneFound() {
        val first = RingerLoan(normal, silent)
        assertEquals(first, RingerLoan.after(first, silent, silent, temporary = true))
        // The owner changed it in between: that is what goes back.
        assertEquals(RingerLoan(vibrate, silent), RingerLoan.after(first, vibrate, silent, temporary = true))
    }
}
