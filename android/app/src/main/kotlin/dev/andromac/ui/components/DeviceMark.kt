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
import androidx.compose.ui.geometry.Offset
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
    val (mac, phone, outline) = remember { listOf(MAC, PHONE, OUTLINE).map { PathParser().parsePathString(it).toPath() } }
    Canvas(modifier.width(AndroMacSize.cardMark).aspectRatio(67.7f / 46f)) {
        scale(size.width / 67.7f, Offset.Zero) {
            drawPath(mac, color)
            drawPath(outline, color, style = Stroke(3f))
            clipRect(top = 46f - 31.6f * fill.value, right = 67.7f, bottom = 46f) {
                drawPath(phone, color)
            }
        }
    }
}

private const val MAC = "M59,8.9 A2.5,2.5 0 0 1 54,8.9 C54,8.099 54,7.514 53.775,6.894 C53.509,6.113 52.887,5.491 52.106,5.225 " +
    "C51.445,5 50.735,5 49.414,5 H14.586 C13.265,5 12.555,5 11.894,5.225 C11.113,5.491 10.491,6.113 " +
    "10.225,6.894 C10,7.555 10,8.265 10,9.586 V28.414 C10,29.735 10,30.445 10.225,31.106 C10.491,31.887 " +
    "11.113,32.509 11.894,32.775 C12.555,33 13.265,33 14.586,33 H47 A2.5,2.5 0 0 1 47,38 H17.229 C13.708,38 " +
    "11.812,38 10.052,37.401 C7.967,36.691 6.309,35.033 5.599,32.948 C5,31.188 5,29.292 5,25.771 V12.229 " +
    "C5,8.708 5,6.812 5.599,5.052 C6.309,2.967 7.967,1.309 10.052,0.599 C11.812,0 13.708,0 17.229,0 H46.771 " +
    "C50.292,0 52.188,0 53.948,0.599 C56.033,1.309 57.691,2.967 58.401,5.052 C59,6.614 59,7.899 59,8.9 Z " +
    "M2.5,41 H47 A2.5,2.5 0 0 1 47,46 H2.5 A2.5,2.5 0 0 1 2.5,41 Z"

private const val PHONE = "M58.92,14.4 H61.28 C63.128,14.4 64.124,14.4 65.048,14.715 C66.142,15.087 67.013,15.958 67.385,17.052 " +
    "C67.7,17.976 67.7,18.972 67.7,20.82 V39.58 C67.7,41.428 67.7,42.424 67.385,43.348 C67.013,44.442 " +
    "66.142,45.313 65.048,45.685 C64.124,46 63.128,46 61.28,46 H58.92 C57.072,46 56.076,46 55.152,45.685 " +
    "C54.058,45.313 53.187,44.442 52.815,43.348 C52.5,42.424 52.5,41.428 52.5,39.58 V20.82 C52.5,18.972 " +
    "52.5,17.976 52.815,17.052 C53.187,15.958 54.058,15.087 55.152,14.715 C56.076,14.4 57.072,14.4 58.92,14.4 " +
    "Z"

/** The middle of the line around the phone while it is away. */
private const val OUTLINE = "M58.127,15.9 H62.073 C63.261,15.9 63.901,15.9 64.495,16.102 C65.199,16.342 65.758,16.901 65.998,17.605 " +
    "C66.2,18.199 66.2,18.839 66.2,20.027 V40.373 C66.2,41.561 66.2,42.201 65.998,42.795 C65.758,43.499 " +
    "65.199,44.058 64.495,44.298 C63.901,44.5 63.261,44.5 62.073,44.5 H58.127 C56.939,44.5 56.299,44.5 " +
    "55.705,44.298 C55.001,44.058 54.442,43.499 54.202,42.795 C54,42.201 54,41.561 54,40.373 V20.027 " +
    "C54,18.839 54,18.199 54.202,17.605 C54.442,16.901 55.001,16.342 55.705,16.102 C56.299,15.9 56.939,15.9 " +
    "58.127,15.9 Z"
