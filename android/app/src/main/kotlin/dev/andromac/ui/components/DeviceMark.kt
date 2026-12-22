// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.vector.PathParser
import dev.andromac.ui.theme.AndroMacSize

/**
 * The app icon's drawing, from the coordinates of ic_launcher_foreground.xml. As in the Mac's menu
 * bar, the phone is an outline while it is away and fills up when it connects. It moves only on
 * that change, so it costs nothing while the screen stands still.
 */
@Composable
fun DeviceMark(connected: Boolean, color: Color, modifier: Modifier = Modifier) {
    val fill = animateFloatAsState(if (connected) 1f else 0f, MaterialTheme.motionScheme.slowEffectsSpec(), label = "phone")
    val mac = remember { PathParser().parsePathString(MAC).toPath() }
    Canvas(modifier.width(AndroMacSize.cardMark).aspectRatio(66f / 46f)) {
        scale(size.width / 66f, Offset.Zero) {
            drawPath(mac, color)
            drawRoundRect(color, Offset(51.25f, 14.75f), Size(13f, 29.5f), CornerRadius(3.25f), Stroke(3.5f))
            clipRect(top = 46f - 33f * fill.value, right = 66f, bottom = 46f) {
                drawRoundRect(color, Offset(49.5f, 13f), Size(16.5f, 33f), CornerRadius(5f))
            }
        }
    }
}

private const val MAC = "M61,9 A9,9 0 0 0 52,0 H14 A9,9 0 0 0 5,9 V29 A9,9 0 0 0 14,38 H45.5 V32 H14 A3,3 0 0 1 11,29 V9 " +
    "A3,3 0 0 1 14,6 H52 A3,3 0 0 1 55,9 Z M45.5,40 H3 A3,3 0 0 0 3,46 H45.5 Z"
