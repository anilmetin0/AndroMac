// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.MotionDurationScale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.andromac.ui.theme.AndroMacSpacing
import kotlin.math.PI
import kotlin.math.sin
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay

/** Which way a feature goes between the two devices. */
enum class Way { TO_MAC, BOTH }

/** What becomes of it on the Mac: something to paste or save, a notification, a Live Activity, a call, an app's window, the pointer. */
enum class Scene { THING, BANNER, LIVE, CALL, WINDOW, POINTER }

/** One thing the app does: [icon] goes [way] in the picture above its row. */
class Feature(val icon: Int, val title: Int, val text: Int, val scene: Scene = Scene.THING, val way: Way = Way.TO_MAC)

private const val WIDTH = 248
private const val HEIGHT = 84

private val ISLAND = Color(0xFF1C1C1E)
private val ANSWER = Color(0xFF34C759)
private val DECLINE = Color(0xFFFF3B30)
private val TIMER = Color(0xFFFF9F0A)
private val APPS = listOf(0xFF34C759, 0xFFFF9500, 0xFFFF3B30, 0xFFAF52DE, 0xFF007AFF, 0xFFFF2D55, 0xFFFFCC00, 0xFF30B0C7, 0xFF5856D6).map(::Color)

private fun time(scene: Scene, way: Way) = when {
    scene == Scene.WINDOW || scene == Scene.POINTER || scene == Scene.LIVE -> 2600
    way == Way.BOTH -> 2000
    else -> 1700
}
private fun ease(part: Float) = FastOutSlowInEasing.transform(part)

private fun span(at: Float, from: Float, to: Float) = ((at - from) / (to - from)).coerceIn(0f, 1f)
private fun mix(from: Float, to: Float, part: Float) = from + (to - from) * part

/**
 * The phone and the Mac, with what goes between them: it leaves the phone and turns up on the Mac's screen as
 * it does there, and something that goes both ways comes back. The phone's screen and the pointer are on both
 * at the same time. Once, then it stands still.
 */
@Composable
fun FeatureArt(icon: Int, modifier: Modifier = Modifier, scene: Scene = Scene.THING, way: Way = Way.TO_MAC, again: Int = 0) {
    val both = way == Way.BOTH
    val trip = remember(icon, scene, again) { Animatable(0f) }
    LaunchedEffect(trip) { trip.animateTo(1f, tween(time(scene, way), easing = LinearEasing)) }
    // A picture each: one painter drawn in several sizes keeps only the last of them.
    val onPhone = painterResource(icon)
    val onMac = painterResource(icon)
    val moving = painterResource(icon)
    val colors = MaterialTheme.colorScheme
    val measurer = rememberTextMeasurer()
    Canvas(modifier.size(WIDTH.dp, HEIGHT.dp).clearAndSetSemantics {}) {
        // Every measure below is in dp from the picture's top left corner.
        scale(density, Offset.Zero) {
            val line = Stroke(2f, cap = StrokeCap.Round)
            fun box(x: Float, y: Float, w: Float, h: Float, r: Float, color: Color, alpha: Float = 1f) =
                drawRoundRect(color, Offset(x, y), Size(w, h), CornerRadius(r), alpha = alpha)
            fun device(x: Float, y: Float, w: Float, h: Float, r: Float) {
                box(x, y, w, h, r, colors.secondaryContainer)
                drawRoundRect(colors.onSurfaceVariant, Offset(x, y), Size(w, h), CornerRadius(r), style = line)
            }
            // Drawn at [full] dp in the screen's own pixels, or it would be a small picture made larger.
            fun icon(picture: Painter, full: Float, x: Float, y: Float, color: Color, alpha: Float = 1f, side: Float = full) {
                val pixels = full * density
                scale(side / pixels, Offset(x, y)) {
                    translate(x - pixels / 2, y - pixels / 2) {
                        with(picture) { draw(Size(pixels, pixels), alpha.coerceIn(0f, 1f), ColorFilter.tint(color)) }
                    }
                }
            }
            device(4f, 5f, 40f, 74f, 10f)
            device(139f, 5f, 98f, 62f, 8f)
            drawLine(colors.onSurfaceVariant, Offset(130f, 77f), Offset(246f, 77f), 4f, StrokeCap.Round)
            // The way between them, with a head where it leads.
            drawLine(colors.outline, Offset(58f, 42f), Offset(122f, 42f), 1.5f, StrokeCap.Round)
            for (side in listOf(-5f, 5f)) {
                drawLine(colors.outline, Offset(122f, 42f), Offset(117f, 42f + side), 1.5f, StrokeCap.Round)
                if (both || scene == Scene.WINDOW) drawLine(colors.outline, Offset(58f, 42f), Offset(63f, 42f + side), 1.5f, StrokeCap.Round)
            }
            val at = trip.value
            // A timer runs on through the picture, the same on both.
            val left = "4:5${9 - (at * 2.99f).toInt()}"
            fun words(text: String, x: Float, y: Float, size: Float, color: Color, alpha: Float = 1f) {
                val laid = measurer.measure(text, TextStyle(fontSize = 14.sp, fontWeight = FontWeight.Medium, fontFeatureSettings = "tnum"), density = Density(1f))
                scale(size / 14f, Offset(x, y)) { drawText(laid, color, Offset(x - laid.size.width / 2f, y - laid.size.height / 2f), alpha) }
            }
            fun arrow(x: Float, y: Float, alpha: Float) {
                val path = Path().apply { moveTo(x, y); lineTo(x, y + 15f); lineTo(x + 4f, y + 11.5f); lineTo(x + 9.5f, y + 11f); close() }
                drawPath(path, Color.Black, alpha)
                drawPath(path, Color.White, alpha, Stroke(1.2f, join = StrokeJoin.Round))
            }
            /** A phone's screen, 40 by 74: its apps, and the middle one opened over them. */
            fun screen(x: Float, y: Float, s: Float, opened: Float, click: Float, alpha: Float) {
                fun part(px: Float, py: Float, w: Float, h: Float, r: Float, color: Color, a: Float) = box(x + px * s, y + py * s, w * s, h * s, r * s, color, a * alpha)
                APPS.forEachIndexed { i, color -> part(5.5f + 10 * (i % 3), 14f + 11 * (i / 3), 9f, 9f, 2.5f, color, 1f) }
                if (opened > 0) part(mix(15.5f, 2f, opened), mix(25f, 2f, opened), mix(9f, 36f, opened), mix(9f, 70f, opened), mix(2.5f, 8f, opened), APPS[4], 1f)
                listOf(22f, 26f, 16f).forEachIndexed { row, w -> part(7f, 16f + 7 * row, w, 3f, 1.5f, Color.White, opened) }
                if (click > 0 && click < 1) mix(3f, 11f, click).let { r -> part(20 - r, 29.5f - r, 2 * r, 2 * r, r, Color.White, .6f * (1 - click)) }
            }
            when (scene) {
                Scene.LIVE -> { icon(onPhone, 20f, 24f, 32f, colors.onSecondaryContainer); words(left, 24f, 53f, 10f, colors.onSecondaryContainer) }
                Scene.WINDOW, Scene.POINTER -> Unit
                else -> icon(onPhone, 22f, 24f, 42f, colors.onSecondaryContainer)
            }

            // The way there ends at .42 or .55; what comes back leaves a little later.
            val there = if (both) .42f else .55f
            val here = span(trip.value, there, there + .16f)
            val then = FastOutSlowInEasing.transform(span(trip.value, there + .16f, there + .4f))
            when (scene) {
                // It lands with a small overshoot.
                Scene.THING -> icon(onMac, 28f, 188f, 36f, colors.onSecondaryContainer, here, 28f * (.6f + .4f * (here + .25f * sin(here * PI.toFloat()))))
                Scene.BANNER -> translate(16f * (1 - here), 0f) {
                    box(177f, 11f, 54f, 21f, 6f, colors.surface, here)
                    icon(onMac, 12f, 187f, 21.5f, colors.primary, here)
                    box(197f, 16.5f, 28f, 3f, 1.5f, colors.onSurface, here)
                    box(197f, 23f, 20f, 3f, 1.5f, colors.outline, here)
                }
                Scene.LIVE -> {
                    // First a capsule in the menu bar, then the card it opens to.
                    val w = mix(33f, 84f, then); val h = mix(9f, 42f, then)
                    box(140f, 6f, 96f, 10f, 5f, colors.outlineVariant)
                    box(188f - w / 2, mix(6.5f, 18f, then), w, h, mix(4.5f, 9f, then), ISLAND, here)
                    icon(onMac, 12f, mix(177f, 156f, then), mix(11f, 29.5f, then), Color.White, here, mix(6f, 12f, then))
                    words(left, mix(190.5f, 214f, then), mix(11f, 29.5f, then), mix(6.5f, 14f, then), TIMER, here)
                    box(166f, 25.5f, 20f, 3f, 1.5f, Color.White, then)
                    box(166f, 31.5f, 13f, 3f, 1.5f, Color.White, .5f * then)
                    for (x in listOf(151f, 189.5f)) box(x, 43f, 35.5f, 11f, 5.5f, Color.White, .18f * then)
                }
                Scene.CALL -> translate(0f, -6f * (1 - here)) {
                    box(148f, 10f, 80f, 24f, 9f, ISLAND, here)
                    drawCircle(ANSWER, 7f, Offset(160f, 22f), here); icon(onMac, 9f, 160f, 22f, Color.White, here)
                    box(171f, 17.5f, 22f, 3f, 1.5f, Color.White, here); box(171f, 24f, 14f, 3f, 1.5f, Color.White, .5f * here)
                    drawCircle(DECLINE, 5.5f, Offset(204f, 22f), then); drawCircle(ANSWER, 5.5f, Offset(218f, 22f), then)
                }
                Scene.WINDOW -> {
                    // The phone's own screen, in a window. A click there opens the app on both.
                    val seen = ease(span(at, .05f, .25f)); val click = span(at, .58f, .72f); val app = ease(span(at, .66f, .86f))
                    val size = .74f * mix(.7f, 1f, seen)
                    screen(4f, 5f, 1f, app, click, 1f)
                    box(188f - 21 * size, 36f - 38 * size, 42 * size, 76 * size, 10.5f * size, colors.surface, seen)
                    screen(188f - 20 * size, 36f - 37 * size, size, app, click, seen)
                    val way = ease(span(at, .25f, .56f))
                    arrow(mix(225f, 188f, way), mix(54f, 31f, way), span(at, .2f, .3f))
                }
                Scene.POINTER -> {
                    // The finger on the phone and the pointer on the Mac make the same way.
                    val along = ease(span(at, .08f, .9f)); val bend = sin(along * PI.toFloat())
                    box(9f, 14f, 30f, 50f, 6f, colors.primary, .2f)
                    drawCircle(colors.primary, 5f, Offset(mix(17f, 31f, along), mix(52f, 27f, along) - 5 * bend))
                    arrow(mix(159f, 211f, along), mix(48f, 20f, along) - 8 * bend, 1f)
                }
            }

            // The screen and the pointer are on both at once: nothing travels.
            if (scene == Scene.WINDOW || scene == Scene.POINTER) return@scale
            val back = if (both) span(trip.value, .6f, .97f) else 0f
            val part = if (back > 0) back else span(trip.value, .04f, there)
            if (part > 0f && part < 1f) {
                val along = FastOutSlowInEasing.transform(part).let { if (back > 0) 1 - it else it }
                val x = mix(24f, 188f, along); val y = 42f - 6f * along - 16f * sin(part * PI.toFloat())
                val seen = (minOf(part, 1 - part) * 7).coerceAtMost(1f)
                drawCircle(colors.primary, 15f, Offset(x, y), seen)
                icon(moving, 18f, x, y, colors.onPrimary, seen)
            }
        }
    }
}

/** The top of a feature's page: the picture, and what it does in a sentence. */
@Composable
fun FeatureIntro(icon: Int, text: Int, scene: Scene = Scene.THING, way: Way = Way.TO_MAC) = GroupCard {
    block {
        Column(
            Modifier.fillMaxWidth().padding(AndroMacSpacing.l),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.m),
        ) {
            FeatureArt(icon, scene = scene, way = way)
            Text(stringResource(text), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
        }
    }
}

/** What the app does: the picture plays each row once, in turn, and again for the one that is tapped. */
@Composable
fun FeatureTour(features: List<Feature>) {
    var at by rememberSaveable { mutableIntStateOf(0) }
    var taps by rememberSaveable { mutableIntStateOf(0) }
    LaunchedEffect(taps) {
        // With animations off in Android the first one stays.
        if (taps > 0 || currentCoroutineContext()[MotionDurationScale]?.scaleFactor == 0f) return@LaunchedEffect
        while (at < features.lastIndex) {
            delay(time(features[at].scene, features[at].way) + 800L)
            at++
        }
    }
    val shown = features[at]
    GroupCard {
        block {
            Box(Modifier.fillMaxWidth().padding(vertical = AndroMacSpacing.l), contentAlignment = Alignment.Center) { FeatureArt(shown.icon, scene = shown.scene, way = shown.way, again = taps) }
        }
        features.forEachIndexed { index, feature ->
            item {
                val container by animateColorAsState(
                    if (index == at) MaterialTheme.colorScheme.surfaceContainerHighest else MaterialTheme.colorScheme.surfaceContainerLow, label = "feature")
                SegmentRow(
                    onClick = { at = index; taps++ },
                    segment = checkNotNull(LocalSegment.current).copy(container = container),
                    supportingContent = { Text(stringResource(feature.text)) },
                    leadingContent = if (compactTextLayout()) null else ({ IconBox(feature.icon) }),
                ) { Text(stringResource(feature.title)) }
            }
        }
    }
}
