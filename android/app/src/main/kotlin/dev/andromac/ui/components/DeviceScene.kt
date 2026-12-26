// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

@file:OptIn(ExperimentalMaterial3ExpressiveApi::class)

package dev.andromac.ui.components

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.core.Link
import kotlin.math.PI
import kotlin.math.sin
import kotlinx.coroutines.flow.conflate
import kotlinx.coroutines.flow.filterNotNull

/**
 * The Mac with the phone in front of it. Their screens are off while they are apart; when they connect the
 * phone comes closer and both light up. What is sent or arrives while the user looks goes from one to the
 * other. Otherwise the picture stands still.
 */
@Composable
fun DeviceScene(connected: Boolean, moved: Link.Moved?, modifier: Modifier = Modifier) {
    val near by animateFloatAsState(if (connected) 1f else 0f, MaterialTheme.motionScheme.slowSpatialSpec(), label = "near")
    val lit by animateFloatAsState(if (connected) 1f else 0f, MaterialTheme.motionScheme.slowEffectsSpec(), label = "lit")
    val trip = remember { Animatable(1f) }
    var thing by remember { mutableStateOf(moved) }
    val latest by rememberUpdatedState(moved)
    LaunchedEffect(Unit) {
        // One after another: of several at once the last one follows the first. One from before is history.
        val old = latest
        snapshotFlow { latest }.filterNotNull().conflate().collect {
            if (it === old) return@collect
            thing = it
            trip.snapTo(0f)
            trip.animateTo(1f, tween(TRIP_MS, easing = LinearEasing))
        }
    }
    val icon = when (thing?.kind) {
        Link.Moved.Kind.NOTIFICATION -> R.drawable.ic_bell
        Link.Moved.Kind.FILE -> R.drawable.ic_file
        else -> R.drawable.ic_clipboard
    }
    // A picture each: one painter drawn in several sizes keeps only the last of them.
    val moving = painterResource(icon)
    val landed = painterResource(icon)
    val colors = MaterialTheme.colorScheme
    val card = colors.secondaryContainer
    val wallpaper = remember(colors.primary) { Wallpaper(colors.primary) }
    Canvas(modifier.size((WIDTH * SHOWN).dp, (HEIGHT * SHOWN).dp).clearAndSetSemantics {}) {
        // Every measure below is in the picture's own units, 108 by 64 from its top left corner.
        scale(density * SHOWN, Offset.Zero) {
            // The Mac: its base first, then the lid and the notch.
            drawPath(BASE, ALUMINIUM)
            drawRoundRect(HINGE, Offset(39f, 55f), Size(14f, 1.6f), CornerRadius(.8f))
            device(MAC, 6f, MAC_SCREEN, 3.5f, wallpaper, lit)
            drawRoundRect(BEZEL, Offset(39f, 1f), Size(14f, 5f), CornerRadius(1.6f))

            val at = trip.value; val now = thing.takeIf { at < 1f }
            val there = if (now == null) 0f else ((at - .44f) / .1f).coerceIn(0f, 1f) * ((1f - at) / .14f).coerceIn(0f, 1f)
            if (now?.toMac == true) landed(landed, now.kind, there, wallpaper.ink)

            translate(APART * (1 - near), 0f) {
                // A gap in the card's colour keeps the phone apart from the Mac behind it.
                drawRoundRect(card, PHONE.topLeft - Offset(2f, 2f), Size(PHONE.width + 4, PHONE.height + 4), CornerRadius(8.5f))
                device(PHONE, 6.5f, PHONE_SCREEN, 4.8f, wallpaper, lit)
                drawCircle(BEZEL, 1.3f, Offset(PHONE.center.x, PHONE_SCREEN.top + 3.2f))
                if (now?.toMac == false) tile(landed, PHONE.center, 15f, there, wallpaper.ink)
            }

            val way = at / .5f
            if (now != null && way < 1f) {
                val along = FastOutSlowInEasing.transform(way).let { if (now.toMac) it else 1 - it }
                val from = PHONE.center; val to = MAC_SCREEN.center
                val place = Offset(from.x + (to.x - from.x) * along, from.y + (to.y - from.y) * along - 8f * sin(way * PI.toFloat()))
                val seen = (minOf(way, 1 - way) * 7).coerceAtMost(1f)
                drawCircle(colors.primary, 10f, place, seen)
                picture(moving, 12f, place, colors.onPrimary, seen)
            }
        }
    }
}

/** A lit screen: a sky and two hills in the app's colour, drawn once and scaled to each device. Night in the dark theme. */
private class Wallpaper(tone: Color) {
    private val night = tone.luminance() > .4f
    private val sky = Brush.verticalGradient(
        if (night) listOf(lerp(tone, NIGHT, .74f), lerp(tone, NIGHT, .12f)) else listOf(lerp(tone, Color.White, .62f), lerp(tone, Color.White, .2f)),
        0f, 1f,
    )
    private val far = if (night) lerp(tone, NIGHT, .5f) else lerp(tone, Color.Black, .12f)
    private val near = if (night) lerp(tone, NIGHT, .82f) else lerp(tone, Color.Black, .42f)
    /** What is written on a white tile. */
    val ink = if (night) lerp(tone, NIGHT, .7f) else tone
    private val hills = Path().apply { moveTo(0f, .62f); cubicTo(.25f, .42f, .5f, .5f, 1f, .72f); lineTo(1f, 1f); lineTo(0f, 1f); close() }
    private val front = Path().apply { moveTo(0f, .86f); cubicTo(.35f, .86f, .6f, .58f, 1f, .56f); lineTo(1f, 1f); lineTo(0f, 1f); close() }
    fun DrawScope.fill(alpha: Float) {
        drawRect(sky, Offset.Zero, Size(1f, 1f), alpha)
        drawPath(hills, far, alpha)
        drawPath(front, near, alpha)
    }
}

private fun DrawScope.device(body: Rect, r: Float, screen: Rect, sr: Float, wallpaper: Wallpaper, lit: Float) {
    drawRoundRect(BEZEL, body.topLeft, body.size, CornerRadius(r))
    drawRoundRect(EDGE, body.topLeft, body.size, CornerRadius(r), Stroke(1f))
    drawRoundRect(OFF, screen.topLeft, screen.size, CornerRadius(sr))
    if (lit <= 0f) return
    clipPath(Path().apply { addRoundRect(RoundRect(screen, CornerRadius(sr))) }) {
        translate(screen.left, screen.top) { scale(screen.width, screen.height, Offset.Zero) { with(wallpaper) { fill(lit.coerceAtMost(1f)) } } }
    }
}

/** What it becomes on the Mac: a notification slides in at the corner, a copy or a file is simply on the screen. */
private fun DrawScope.landed(of: Painter, kind: Link.Moved.Kind, there: Float, tint: Color) {
    if (kind != Link.Moved.Kind.NOTIFICATION) return tile(of, MAC_SCREEN.center, 21f, there, tint)
    translate(8f * (1 - there), 0f) {
        drawRoundRect(Color.White, Offset(33f, 8.5f), Size(37f, 14f), CornerRadius(4f), alpha = there)
        picture(of, 9f, Offset(40.5f, 15.5f), tint, there)
        drawRoundRect(Color.Black, Offset(47.5f, 12.2f), Size(18f, 2.2f), CornerRadius(1.1f), alpha = .75f * there)
        drawRoundRect(Color.Black, Offset(47.5f, 16.7f), Size(12f, 2.2f), CornerRadius(1.1f), alpha = .35f * there)
    }
}

/** Arrives with a small overshoot. */
private fun DrawScope.tile(of: Painter, at: Offset, side: Float, there: Float, tint: Color) {
    if (there <= 0f) return
    val now = side * (.7f + .3f * (there + .3f * sin(there * PI.toFloat())))
    drawRoundRect(Color.White, at - Offset(now / 2, now / 2), Size(now, now), CornerRadius(now * .27f), alpha = there)
    picture(of, side * .66f, at, tint, there)
}

/** Drawn at [full] units in the screen's own pixels, or it would be a small picture made larger. */
private fun DrawScope.picture(of: Painter, full: Float, at: Offset, color: Color, alpha: Float) {
    val pixels = full * density * SHOWN
    scale(full / pixels, at) {
        translate(at.x - pixels / 2, at.y - pixels / 2) { with(of) { draw(Size(pixels, pixels), alpha.coerceIn(0f, 1f), ColorFilter.tint(color)) } }
    }
}

private const val WIDTH = 108
private const val HEIGHT = 64
/** Leaves room for the Mac's name beside it on a narrow phone. */
private const val SHOWN = .86f
private const val APART = 7f
private const val TRIP_MS = 1900

private val MAC = Rect(4.5f, .5f, 87.5f, 54f)
private val MAC_SCREEN = Rect(7.5f, 3.5f, 84.5f, 51f)
private val PHONE = Rect(75.5f, 13.5f, 100.5f, 63.5f)
private val PHONE_SCREEN = Rect(77.5f, 15.5f, 98.5f, 61.5f)

private val NIGHT = Color(0xFF0A1436)
private val BEZEL = Color(0xFF14161B)
private val EDGE = Color(0xFF8D929C)
private val OFF = Color(0xFF292C34)
private val HINGE = Color(0xFF868B95)
private val ALUMINIUM = Brush.verticalGradient(listOf(Color(0xFFD5D8DE), Color(0xFFA0A5AF)), 54f, 59f)
private val BASE = Path().apply { addRoundRect(RoundRect(0f, 54f, 92f, 59f, CornerRadius(1f), CornerRadius(1f), CornerRadius(4f), CornerRadius(4f))) }
