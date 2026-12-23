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
    Canvas(modifier.width(AndroMacSize.cardMark).aspectRatio(67.7f / 46f)) {
        scale(size.width / 67.7f, Offset.Zero) {
            drawPath(mac, color)
            drawRoundRect(color, Offset(54f, 15.9f), Size(12.2f, 28.6f), CornerRadius(2.7f), Stroke(3f))
            clipRect(top = 46f - 31.6f * fill.value, right = 67.7f, bottom = 46f) {
                drawRoundRect(color, Offset(52.5f, 14.4f), Size(15.2f, 31.6f), CornerRadius(4.2f))
            }
        }
    }
}

private const val MAC = "M59,8.9 A2.5,2.5 0 0 1 54,8.9 V8 A3,3 0 0 0 51,5 H13 A3,3 0 0 0 10,8 V30 A3,3 0 0 0 13,33 H47 A2.5,2.5 0 0 1 47,38 " +
    "H13 A8,8 0 0 1 5,30 V8 A8,8 0 0 1 13,0 H51 A8,8 0 0 1 59,8 Z " +
    "M2.5,41 H47 A2.5,2.5 0 0 1 47,46 H2.5 A2.5,2.5 0 0 1 2.5,41 Z"
