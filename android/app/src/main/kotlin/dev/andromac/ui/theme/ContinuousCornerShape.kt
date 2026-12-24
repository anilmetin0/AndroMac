// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.theme

import androidx.compose.foundation.shape.CornerBasedShape
import androidx.compose.foundation.shape.CornerSize
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.toRect
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.util.lerp
import dev.andromac.core.ContinuousCorner

/** Material's rounded rectangle with the corner of [ContinuousCorner], the same one AndroMac has on the Mac. */
class ContinuousCornerShape(topStart: CornerSize, topEnd: CornerSize, bottomEnd: CornerSize, bottomStart: CornerSize) :
    CornerBasedShape(topStart, topEnd, bottomEnd, bottomStart) {

    constructor(size: Dp) : this(CornerSize(size), CornerSize(size), CornerSize(size), CornerSize(size))

    override fun createOutline(
        size: Size, topStart: Float, topEnd: Float, bottomEnd: Float, bottomStart: Float, layoutDirection: LayoutDirection,
    ): Outline {
        if (topStart + topEnd + bottomEnd + bottomStart == 0f) return Outline.Rectangle(size.toRect())
        val ltr = layoutDirection == LayoutDirection.Ltr
        val tl = if (ltr) topStart else topEnd
        val tr = if (ltr) topEnd else topStart
        val br = if (ltr) bottomEnd else bottomStart
        val bl = if (ltr) bottomStart else bottomEnd
        val (w, h) = size
        // Two corners share their edge by their radii.
        fun room(r: Float, beside: Float, across: Float) =
            if (r == 0f) 0f else minOf(w * r / (r + beside), h * r / (r + across))
        val path = Path()
        // Clockwise: each corner from the edge it is reached by to the one it leaves on.
        fun corner(r: Float, room: Float, x: Float, y: Float, inX: Float, inY: Float, outX: Float, outY: Float) {
            val c = ContinuousCorner.curve(r, room)
            fun px(i: Int) = x + inX * c[i] + outX * c[i + 1]
            fun py(i: Int) = y + inY * c[i] + outY * c[i + 1]
            if (path.isEmpty) path.moveTo(px(0), py(0)) else path.lineTo(px(0), py(0))
            for (i in 2..14 step 6) path.cubicTo(px(i), py(i), px(i + 2), py(i + 2), px(i + 4), py(i + 4))
        }
        corner(tl, room(tl, tr, bl), 0f, 0f, 0f, 1f, 1f, 0f)
        corner(tr, room(tr, tl, br), w, 0f, -1f, 0f, 0f, 1f)
        corner(br, room(br, bl, tr), w, h, 0f, -1f, -1f, 0f)
        corner(bl, room(bl, br, tl), 0f, h, 1f, 0f, 0f, -1f)
        path.close()
        return Outline.Generic(path)
    }

    override fun copy(topStart: CornerSize, topEnd: CornerSize, bottomEnd: CornerSize, bottomStart: CornerSize) =
        ContinuousCornerShape(topStart, topEnd, bottomEnd, bottomStart)

    /** Also from and to Material's own round shapes: a pressed button goes from one to the other. */
    override fun lerp(other: Any?, t: Float): Any? {
        if (other !is CornerBasedShape) return null
        fun mix(a: CornerSize, b: CornerSize) = object : CornerSize {
            override fun toPx(shapeSize: Size, density: Density) = lerp(a.toPx(shapeSize, density), b.toPx(shapeSize, density), t)
        }
        return ContinuousCornerShape(
            mix(topStart, other.topStart), mix(topEnd, other.topEnd), mix(bottomEnd, other.bottomEnd), mix(bottomStart, other.bottomStart),
        )
    }

    override fun equals(other: Any?) = other is ContinuousCornerShape && topStart == other.topStart && topEnd == other.topEnd &&
        bottomEnd == other.bottomEnd && bottomStart == other.bottomStart

    override fun hashCode() = listOf(topStart, topEnd, bottomEnd, bottomStart).hashCode()
}
