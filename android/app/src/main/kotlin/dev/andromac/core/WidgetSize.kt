// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import kotlin.math.ceil

/**
 * What a home screen widget shows at which size. [width] and [height] are the least it needs, in dp,
 * with text at 1.3; [ring] is how wide its battery ring is. A [narrow] one has no room for the name
 * beside a longer status. Free of Android, so the choice is tested on a plain JVM.
 */
enum class WidgetSize(
    val width: Int, val height: Int, val ring: Int, val narrow: Boolean = false, val song: Boolean = false,
) {
    // The ring alone, then with the name under it
    DOT(40, 40, 40), RING(72, 72, 60), DISC(104, 104, 88),
    RING_NAME(110, 140, 64, narrow = true), DISC_NAME(170, 200, 104),
    // One row
    LINE(110, 44, 44, narrow = true), LINE_WIDE(200, 44, 44), BAR(310, 44, 44, narrow = true),
    // Two columns
    SQUARE_LOW(135, 110, 40, narrow = true), SQUARE(110, 176, 48, narrow = true), SQUARE_SONG(150, 250, 56, narrow = true, song = true),
    // Wider: the name, and buttons with their names under them from FULL on
    LOW(200, 110, 40), FULL(250, 140, 44), SONG(250, 200, 44, song = true), LARGE(250, 290, 64, song = true);

    /** One size at one place in the launcher's choice. */
    data class Spot(val width: Int, val height: Int, val size: WidgetSize)

    companion object {
        /** The launcher takes the closest that fits, so [BAR] would win over a taller one unless that is offered as wide. */
        val MAC = listOf(DOT, RING, LINE, LINE_WIDE, BAR, SQUARE_LOW, SQUARE, SQUARE_SONG, LOW, FULL, SONG, LARGE).map(::spot) +
            listOf(LOW, FULL, SONG, LARGE).map { Spot(BAR.width, it.height, it) }

        val BATTERY = listOf(DOT, RING, DISC, LINE, LINE_WIDE, RING_NAME, DISC_NAME).map(::spot)

        private fun spot(size: WidgetSize) = Spot(size.width, size.height, size)

        /** Android's own choice (`RemoteViews.findBestFitLayout`), for older versions and to know what is shown. */
        fun pick(spots: List<Spot>, width: Float, height: Float): WidgetSize {
            val fitting = spots.filter { ceil(width) + 1 > it.width && ceil(height) + 1 > it.height }
            return (fitting.minByOrNull { (width - it.width).let { d -> d * d } + (height - it.height).let { d -> d * d } }
                ?: spots.minBy { it.width * it.height }).size
        }
    }
}
