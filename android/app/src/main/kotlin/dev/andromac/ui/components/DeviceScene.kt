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
import androidx.compose.runtime.derivedStateOf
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
import androidx.compose.ui.geometry.boundingRect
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
import dev.andromac.core.Protocol.MacShape
import dev.andromac.ui.theme.AndroMacSize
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
fun DeviceScene(
    connected: Boolean, moved: Link.Moved?, modifier: Modifier = Modifier, shape: MacShape = MacShape.NOTCH,
    /** What is behind the picture. */
    card: Color = MaterialTheme.colorScheme.secondaryContainer,
) {
    val near by animateFloatAsState(if (connected) 1f else 0f, MaterialTheme.motionScheme.slowSpatialSpec(), label = "near")
    val lit by animateFloatAsState(if (connected) 1f else 0f, MaterialTheme.motionScheme.slowEffectsSpec(), label = "lit")
    val trip = remember { Animatable(1f) }
    // From .54 to .86 what arrived just lies there: one drawing does for all of it.
    val at by remember { derivedStateOf { trip.value.let { if (it > .54f && it < .86f) .7f else it } } }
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
    val wallpaper = remember(colors.primary) { Wallpaper(colors.primary) }
    Canvas(modifier.size((WIDTH * SHOWN).dp, (HEIGHT * SHOWN).dp).clearAndSetSemantics {}) {
        // Every measure below is in the picture's own units, 108 by 64 from its top left corner.
        scale(density * SHOWN, Offset.Zero) {
            val screen = mac(shape, wallpaper, lit)
            val middle = screen.boundingRect.center

            val now = thing.takeIf { at < 1f }
            val there = if (now == null) 0f else ((at - .44f) / .1f).coerceIn(0f, 1f) * ((1f - at) / .14f).coerceIn(0f, 1f)
            if (now?.toMac == true) landed(landed, now.kind, there, wallpaper.ink, screen.boundingRect)

            translate(APART * (1 - near), 0f) {
                // A gap in the card's colour keeps the phone apart from the Mac behind it.
                drawRoundRect(card, PHONE.topLeft - Offset(2f, 2f), Size(PHONE.width + 4, PHONE.height + 4), CornerRadius(6.7f))
                device(RoundRect(PHONE, CornerRadius(4.7f)), RoundRect(PHONE_SCREEN, CornerRadius(3.6f)), wallpaper, lit)
                drawCircle(BEZEL, .76f, Offset(PHONE.center.x, PHONE_SCREEN.top + 1.73f))
                if (now?.toMac == false) tile(landed, PHONE.center, 15f, there, wallpaper.ink)
            }

            val way = at / .5f
            if (now != null && way < 1f) {
                val along = FastOutSlowInEasing.transform(way).let { if (now.toMac) it else 1 - it }
                val from = PHONE.center; val to = middle
                val place = Offset(from.x + (to.x - from.x) * along, from.y + (to.y - from.y) * along - 8f * sin(way * PI.toFloat()))
                val seen = (minOf(way, 1 - way) * 7).coerceAtMost(1f)
                drawCircle(colors.primary, 10f, place, seen)
                picture(moving, 12f, place, colors.onPrimary, seen)
            }
        }
    }
}

/** The Mac alone, beside its name in a list. */
@Composable
fun MacPicture(shape: MacShape, modifier: Modifier = Modifier) {
    val tone = MaterialTheme.colorScheme.primary
    val wallpaper = remember(tone) { Wallpaper(tone) }
    Canvas(modifier.size(AndroMacSize.rowIcon, AndroMacSize.rowIcon * MAC_HEIGHT / MAC_WIDTH).clearAndSetSemantics {}) {
        scale(size.width / MAC_WIDTH, Offset.Zero) { mac(shape, wallpaper, 1f) }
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

/**
 * A MacBook in the picture's units, from Apple's measures and front views: the lid, the black [side]s, [top] and [chin]
 * around the screen, the radii of the lid and of the screen, and how thick the [base] looks.
 */
private class Lid(
    val wide: Float, val high: Float, val side: Float, val top: Float, val chin: Float, val corner: Float, val glass: Float, val base: Float,
    val low: Float = .6f,
)

private fun lid(shape: MacShape) = when (shape) {
    MacShape.ISLAND -> Lid(76f, 51.8f, 1.8f, 1.8f, 2.5f, 5.5f, 3.7f, 4.6f, 3f)
    MacShape.NOTCH -> Lid(76f, 51.8f, 1.8f, 1.8f, 3f, 5.5f, 3.7f, 4.6f)
    MacShape.AIR -> Lid(73.9f, 50.3f, 2f, 2f, 3.2f, 5f, 3f, 3.2f)
    MacShape.NEO -> Lid(72.3f, 48.4f, 2.6f, 2.6f, 4f, 4.2f, 1.4f, 3.7f)
    MacShape.LAPTOP -> Lid(73.9f, 49.7f, 2.6f, 3.6f, 4.2f, 3.6f, .5f, 4.3f)
    MacShape.WEDGE -> Lid(73.9f, 49.7f, 2.6f, 3.8f, 4.2f, 3.6f, .5f, 3.3f)
    else -> null
}

/** Draws the Mac as it is, whatever stands under its screen first. Returns the screen. */
private fun DrawScope.mac(shape: MacShape, wallpaper: Wallpaper, lit: Float): RoundRect {
    val lid = lid(shape) ?: return desktop(shape, wallpaper, lit)
    val end = 58.6f - lid.base
    val left = MIDDLE - lid.wide / 2; val reach = lid.wide * .605f
    val screen = outline(left + lid.side, end - lid.high + lid.top, left + lid.wide - lid.side, end - lid.chin, lid.glass, lid.low)
    if (shape == MacShape.WEDGE) {
        // Thin at the front and at both ends, it lies on the table.
        drawPath(
            Path().apply {
                moveTo(MIDDLE - reach, end); lineTo(MIDDLE + reach, end)
                cubicTo(MIDDLE + reach - 2, end + 1.6f, MIDDLE + reach - 10, 59.4f, MIDDLE + reach - 21, 59.4f)
                lineTo(MIDDLE - reach + 21, 59.4f); cubicTo(MIDDLE - reach + 10, 59.4f, MIDDLE - reach + 2, end + 1.6f, MIDDLE - reach, end); close()
            },
            ALUMINIUM,
        )
    } else {
        // Two of its four feet can be seen from the front.
        for (x in listOf(MIDDLE - reach + 9, MIDDLE + reach - 19)) drawPath(box(x, 57.5f, x + 10, 59.6f, 0f, 1f), FOOT)
        drawPath(box(MIDDLE - reach, end, MIDDLE + reach, 58.6f, .8f, minOf(lid.base * .74f, 3.4f)), ALUMINIUM)
    }
    drawPath(box(38.5f, end, 53.5f, end + lid.base * .36f, 0f, 1.5f), HINGE)
    device(outline(left, end - lid.high, left + lid.wide, end, lid.corner, 1f), screen, wallpaper, lit)
    if (shape == MacShape.ISLAND) drawPath(box(44.6f, screen.top + .4f, 47.4f, screen.top + 1.9f, .75f, .75f), BEZEL)
    if (shape == MacShape.NOTCH || shape == MacShape.AIR) drawPath(box(41.2f, screen.top - .5f, 50.8f, screen.top + 2.4f, 0f, 1.2f), BEZEL)
    return screen
}

/** iMac 547 x 461 mm, or the Mac beside a Studio Display of 623 x 478. */
private fun DrawScope.desktop(shape: MacShape, wallpaper: Wallpaper, lit: Float): RoundRect {
    if (shape == MacShape.IMAC) {
        drawPath(box(37.5f, 47f, 54.5f, 60f, 0f, 0f), STAND)
        drawPath(box(37.5f, 59f, 54.5f, 60.6f, 0f, .8f), FEET)
        val screen = outline(12.2f, 2.3f, 79.8f, 40.3f, .8f, .8f)
        device(outline(10.4f, .5f, 81.6f, 48f, 2.4f, 2.4f), screen, wallpaper, lit)
        drawPath(box(10.9f, 41.6f, 81.1f, 47.5f, 0f, 1.9f), CHIN)
        return screen
    }
    // A Mac Pro is taller than the display on its stand, so both are drawn smaller.
    val tower = shape == MacShape.TOWER
    val size = if (tower) .83f else 1f
    val left = if (tower) 27f else 7f; val end = 60.6f
    fun x(at: Float) = left + at * size
    fun y(up: Float) = end - up * size
    drawPath(box(x(31.5f), y(16.6f), x(46.5f), end - .6f, 0f, 0f), STAND)
    drawPath(box(x(31.5f), y(1.6f), x(46.5f), end, 0f, .8f), FEET)
    val screen = outline(x(1.6f), y(58.5f), x(76.4f), y(16.4f), 1f, 1f)
    device(outline(x(0f), y(60.1f), x(78f), y(14.8f), 2.4f, 2.4f), screen, wallpaper, lit)
    if (tower) {
        for (foot in listOf(2.6f, 17.4f)) drawRoundRect(HANDLE, Offset(foot, .8f), Size(3f, 59.8f), CornerRadius(1.5f))
        drawPath(box(1f, 4.2f, 22f, 57.6f, 1.6f, 1.6f), CHIN)
        for (row in 0..10) for (column in 0..3) drawCircle(BEZEL, 1.75f, Offset(4.3f + column * 4.5f, 8.2f + row * 4.5f), .8f)
        return screen
    }
    val (wide, high) = when (shape) { MacShape.MINI -> 15.9f to 6.3f; MacShape.FLAT -> 24.7f to 4.6f; MacShape.STUDIO -> 24.7f to 11.9f; else -> return screen }
    drawPath(box(7f, end - high, 7f + wide, end, 1.8f, 1.8f), FEET)
    // The older mini has nothing in front but its light.
    if (shape == MacShape.FLAT) drawCircle(BEZEL, .45f, Offset(7f + wide - 2.6f, end - 1.6f))
    else for (at in listOf(9.6f, 13f)) drawRoundRect(BEZEL, Offset(at, 57.2f), Size(2.2f, .9f), CornerRadius(.45f))
    return screen
}

/** [top] and [bottom] are the radii of those corners. */
private fun outline(left: Float, y: Float, right: Float, end: Float, top: Float, bottom: Float) =
    RoundRect(left, y, right, end, CornerRadius(top), CornerRadius(top), CornerRadius(bottom), CornerRadius(bottom))

private fun box(left: Float, y: Float, right: Float, end: Float, top: Float, bottom: Float) =
    Path().apply { addRoundRect(outline(left, y, right, end, top, bottom)) }

private fun DrawScope.device(body: RoundRect, screen: RoundRect, wallpaper: Wallpaper, lit: Float) {
    val whole = Path().apply { addRoundRect(body) }
    val glass = Path().apply { addRoundRect(screen) }
    drawPath(whole, BEZEL)
    drawPath(whole, EDGE, style = Stroke(1f))
    drawPath(glass, OFF)
    if (lit <= 0f) return
    clipPath(glass) {
        translate(screen.left, screen.top) { scale(screen.width, screen.height, Offset.Zero) { with(wallpaper) { fill(lit.coerceAtMost(1f)) } } }
    }
}

/** What it becomes on the Mac: a notification slides in at the corner, a copy or a file is simply on the screen. */
private fun DrawScope.landed(of: Painter, kind: Link.Moved.Kind, there: Float, tint: Color, screen: Rect) {
    if (kind != Link.Moved.Kind.NOTIFICATION) return tile(of, screen.center, 21f, there, tint)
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
/** Across a MacBook. */
private const val MIDDLE = 46f
private const val MAC_WIDTH = 92f
private const val MAC_HEIGHT = 61f
/** Leaves room for the Mac's name beside it on a narrow phone. */
private const val SHOWN = .86f
private const val APART = 7f
private const val TRIP_MS = 1900

// A Pixel 11: 72.0 x 152.8 mm around 1080 x 2424 at 422 ppi. Larger than beside a real Mac, to be seen at this size.
private val PHONE = Rect(76.9f, 14f, 100.2f, 63.5f)
private val PHONE_SCREEN = Rect(78.03f, 15.13f, 99.07f, 62.37f)

private val NIGHT = Color(0xFF0A1436)
private val BEZEL = Color(0xFF14161B)
private val EDGE = Color(0xFF8D929C)
private val OFF = Color(0xFF292C34)
private val HINGE = Color(0xFF868B95)
private val FOOT = Color(0xFF666B76)
private val ALUMINIUM = Brush.verticalGradient(listOf(Color(0xFFD5D8DE), Color(0xFFA0A5AF)), 54f, 58.6f)
/** Under a desktop's screen: the neck in the screen's shadow, the plate and the box beside it in the light. */
private val STAND = Brush.verticalGradient(listOf(Color(0xFF7F848E), Color(0xFFB4B8C1)), 43f, 58f)
private val FEET = Brush.verticalGradient(listOf(Color(0xFFDDE0E5), Color(0xFFA4A9B3)), 46f, 61f)
private val HANDLE = Color(0xFFB9BDC6)
private val CHIN = Brush.verticalGradient(listOf(Color(0xFFD9DCE2), Color(0xFFBFC4CC)), 41.6f, 47.5f)
