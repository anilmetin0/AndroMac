// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.CopySignals
import dev.andromac.core.CopySignals.Sign.APP_TOAST
import dev.andromac.core.CopySignals.Sign.READER_TOAST
import dev.andromac.core.CopySignals.Sign.SYSTEM_TOAST
import dev.andromac.core.CopySignals.Sign.TAP
import kotlin.test.Test
import kotlin.test.assertEquals

class CopySignalsTest {

    private val signals = CopySignals()
    private fun reads(vararg at: Pair<CopySignals.Sign, Long>, mac: Long = 0) =
        at.map { (sign, now) -> signals.shouldRead(sign, now, mac) }

    @Test fun `a tap is read and the toast for it is not`() =
        assertEquals(listOf(true, false, true), reads(TAP to 0, SYSTEM_TOAST to 200, SYSTEM_TOAST to 3_000))

    @Test fun `an app's toast is read at once and the system's for the same copy is not`() {
        reads(SYSTEM_TOAST to 0)
        assertEquals(listOf(true, false, true), reads(APP_TOAST to 20_000, SYSTEM_TOAST to 23_500, SYSTEM_TOAST to 25_000))
    }

    @Test fun `an app's toast after the system's says nothing new`() =
        assertEquals(listOf(true, false), reads(SYSTEM_TOAST to 20_000, APP_TOAST to 22_000))

    @Test fun `the Mac's own text is not a copy but one made right after it is`() =
        assertEquals(listOf(false, true), reads(SYSTEM_TOAST to 10_100, SYSTEM_TOAST to 12_000, mac = 10_000))

    @Test fun `an app that writes late is read at its toast`() {
        reads(TAP to 0)
        signals.foundNothing()
        assertEquals(listOf(true), reads(SYSTEM_TOAST to 400))
    }

    @Test fun `the system's reader is the first sign and the toast queued behind it is not another`() =
        assertEquals(listOf(true, false, true), reads(READER_TOAST to 0, SYSTEM_TOAST to 4_000, READER_TOAST to 6_500))

    @Test fun `after a tap neither the reader's toast nor the system's is read again`() =
        assertEquals(listOf(true, false, false), reads(TAP to 0, READER_TOAST to 60, SYSTEM_TOAST to 4_000))

    @Test fun `the reader taking the Mac's own text is not a copy but its next one is`() =
        assertEquals(
            listOf(false, false, true),
            reads(READER_TOAST to 10_050, SYSTEM_TOAST to 14_000, READER_TOAST to 15_000, mac = 10_000),
        )

    @Test fun `without system toasts the app's is the only sign`() =
        assertEquals(listOf(true, false, true), reads(APP_TOAST to 0, APP_TOAST to 2_000, APP_TOAST to 9_000))
}
