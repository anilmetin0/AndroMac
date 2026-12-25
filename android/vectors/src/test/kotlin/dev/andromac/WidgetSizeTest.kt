// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import dev.andromac.core.WidgetSize
import dev.andromac.core.WidgetSize.*
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class WidgetSizeTest {
    private fun mac(width: Int, height: Int) = WidgetSize.pick(WidgetSize.MAC, width.toFloat(), height.toFloat())
    private fun battery(width: Int, height: Int) = WidgetSize.pick(WidgetSize.BATTERY, width.toFloat(), height.toFloat())

    @Test fun everySizeHasItsPlace() {
        assertEquals(RING, mac(80, 95))
        assertEquals(LINE, mac(170, 85))
        assertEquals(LINE_WIDE, mac(265, 85))
        assertEquals(BAR, mac(360, 85))
        assertEquals(SQUARE_LOW, mac(165, 150))
        assertEquals(SQUARE, mac(165, 190))
        assertEquals(SQUARE_SONG, mac(170, 300))
        assertEquals(LOW, mac(360, 125))
        assertEquals(FULL, mac(360, 180))
        assertEquals(SONG, mac(360, 215))
        assertEquals(LARGE, mac(450, 320))
        assertEquals(RING, battery(80, 95))
        assertEquals(RING_NAME, battery(165, 190))
        assertEquals(DISC_NAME, battery(265, 300))
    }

    @Test fun oneRowNeverWinsOnceThereIsRoomForButtonsUnderTheName() {
        for (width in 310..900) for (height in 112..700) assertTrue(mac(width, height) >= SQUARE, "$width x $height")
    }

    @Test fun whatIsPickedFits() {
        for (spots in listOf(WidgetSize.MAC, WidgetSize.BATTERY)) for (width in 40..900) for (height in 40..700) {
            val size = WidgetSize.pick(spots, width.toFloat(), height.toFloat())
            assertTrue(size.width <= width + 1 && size.height <= height + 1, "$size in $width x $height")
        }
    }

    /** More than this and the launcher refuses the widget. */
    @Test fun noMoreLayoutsThanAndroidTakes() = assertTrue(WidgetSize.MAC.size <= 16)
}
