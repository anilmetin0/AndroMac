// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

/**
 * The corner macOS and iOS draw (`.continuous`): it eases into the straight edges instead of
 * meeting them at once, as a quarter circle does. Android-free, so the curve is unit-tested.
 */
object ContinuousCorner {
    /** How far the curve reaches along each edge, in radii, where there is room for it. */
    const val REACH = 1.52866f

    /**
     * Ten distances from the corner, along the two edges in turn: where the curve leaves the first
     * edge, then three Béziers of two controls and an end. [room] is the edge this corner may use;
     * with less of it than [REACH] the ease is shorter, down to about a quarter circle.
     */
    fun curve(radius: Float, room: Float): FloatArray {
        if (radius <= 0f) return FloatArray(20)
        val reach = (room / radius).coerceIn(1f, REACH)
        val near = 0.82f + 0.0915f * (reach - 1)
        val far = 0.96f + 0.243f * (reach - 1)
        return floatArrayOf(
            reach, 0f, far, 0f, near, 0f, 0.63149f, 0.07491f,
            0.37282f, 0.16906f, 0.16906f, 0.37282f, 0.07491f, 0.63149f,
            0f, near, 0f, far, 0f, reach,
        ).also { for (i in it.indices) it[i] *= radius }
    }
}
