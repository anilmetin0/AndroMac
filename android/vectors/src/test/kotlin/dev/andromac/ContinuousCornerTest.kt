// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.ContinuousCorner
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals

class ContinuousCornerTest {
    /** The numbers SwiftUI's `Path(roundedRect:cornerRadius:style: .continuous)` gives for a radius of 1. */
    @Test
    fun itIsTheCurveSwiftUIDraws() {
        val roomy = ContinuousCorner.curve(1f, 5f)
        listOf(1.52866f, 1.08849f, 0.86841f, 0.63149f).forEachIndexed { i, x -> assertEquals(x, roomy[i * 2], 0.0005f) }
        // 2.4 high: 1.2 for each of the two corners
        val tight = ContinuousCorner.curve(1f, 1.2f)
        listOf(1.2f, 1.00861f, 0.83831f, 0.63149f).forEachIndexed { i, x -> assertEquals(x, tight[i * 2], 0.0005f) }
    }

    @Test
    fun itIsTheSameFromBothEdgesAndGrowsWithTheRadius() {
        val c = ContinuousCorner.curve(20f, 100f)
        assertContentEquals(c, c.reversedArray())
        assertEquals(20 * ContinuousCorner.REACH, c[0], 0.001f)
        assertContentEquals(FloatArray(20), ContinuousCorner.curve(0f, 0f))
    }
}
