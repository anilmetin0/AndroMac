// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import android.os.Build
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import dev.andromac.ui.theme.AndroMacSpacing
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

/** The room the floating [TabBar] takes from a page: its list runs on underneath, its last row does not. */
val LocalTabBarRoom = compositionLocalOf { PaddingValues(0.dp) }

/** [filled] is drawn while the place is open: more than its colour says where you are. */
class Tab(@param:StringRes val label: Int, @param:DrawableRes val icon: Int, @param:DrawableRes val filled: Int)

private val ITEM = DpSize(76.dp, 52.dp)
private val INSET = 6.dp
/** The bar across, with the gap to the screen's edge. */
val TAB_BAR_ROOM = ITEM.height + INSET * 2 + AndroMacSpacing.l

/** The pill's scale: a little larger once lifted, longer [along] its way the faster it goes and thinner across. */
private fun grown(lift: Float, speed: Float, along: Boolean): Float {
    val stretch = (abs(speed) * 0.02f).coerceAtMost(0.22f)
    return 1f + 0.07f * lift + if (along) stretch else -stretch * 0.4f
}

/** Records what it draws into [layer], which [TabBar] shows blurred. Nothing is recorded where there is no blur. */
fun Modifier.behindTabBar(layer: GraphicsLayer): Modifier = if (Build.VERSION.SDK_INT < 31) this else drawWithContent {
    layer.record { this@drawWithContent.drawContent() }
    drawLayer(layer)
}

/**
 * The app's places, floating over the page on a sheet of glass: what scrolls under it shows blurred.
 * Before Android 12 there is no blur to draw with, and the sheet is solid. [upright] on a wide screen.
 * A tap opens a place, and so does a finger that slides along the bar and lets go over it. Held or on
 * its way, the pill lifts into a [Lens] and stretches with its speed; at rest nothing of that is drawn.
 */
@Composable
fun TabBar(tabs: List<Tab>, selected: Int, onSelect: (Int) -> Unit, behind: GraphicsLayer, upright: Boolean, modifier: Modifier = Modifier) {
    val colors = MaterialTheme.colorScheme
    val haptics = LocalHapticFeedback.current
    val dark = colors.surface.luminance() < 0.5f
    val blur = rememberGraphicsLayer()
    var origin by remember { mutableStateOf(Offset.Zero) }
    val glass = Build.VERSION.SDK_INT >= 31
    val pane = remember { if (Build.VERSION.SDK_INT >= 33) Pane() else null }
    val tint = colors.surfaceContainerHigh.copy(alpha = if (!glass) 1f else if (pane != null) { if (dark) 0.5f else 0.55f } else if (dark) 0.72f else 0.78f)
    val scope = rememberCoroutineScope()
    val at = remember { Animatable(selected.toFloat()) }
    var sliding by remember { mutableStateOf(false) }
    // Where the finger is. [at] follows it a moment later, and moves of one frame added to that lost each other.
    var finger by remember { mutableFloatStateOf(0f) }
    val move = MaterialTheme.motionScheme.fastSpatialSpec<Float>()
    val touches = remember { List(tabs.size) { MutableInteractionSource() } }
    val pressed = touches.map { it.collectIsPressedAsState().value }.indexOf(true)
    // The pill sets out as the finger lands, not when it lifts and the page opens.
    val goal = if (pressed >= 0) pressed else selected
    LaunchedEffect(goal, sliding) { if (!sliding) at.animateTo(goal.toFloat(), move) }
    // The place under the pill: its icon fills as the finger passes, before anything opens.
    val shown = if (sliding) finger.roundToInt() else goal
    // A narrow screen or a large display size leaves less than four full places across.
    val room = LocalWindowInfo.current.containerDpSize.width - (AndroMacSpacing.l + INSET) * 2
    val item = if (upright) ITEM else DpSize(minOf(ITEM.width, room / tabs.size), ITEM.height)
    val step = with(LocalDensity.current) { (if (upright) item.height else item.width).toPx() }
    val insetPx = with(LocalDensity.current) { INSET.toPx() }
    val slide = rememberDraggableState { moved ->
        val before = finger.roundToInt()
        val to = (finger + moved / step).coerceIn(0f, tabs.lastIndex.toFloat())
        finger = to
        if (to.roundToInt() != before) haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
        // A finger that set out from another tab than the pill's is caught up with, not jumped to.
        scope.launch { at.animateTo(to, spring(stiffness = Spring.StiffnessHigh)) }
    }
    val lift = animateFloatAsState(if (sliding || pressed >= 0 || at.isRunning) 1f else 0f, MaterialTheme.motionScheme.defaultEffectsSpec(), label = "lift")
    val lens = remember { if (Build.VERSION.SDK_INT >= 33) Lens() else null }
    val mirrored = !upright && LocalLayoutDirection.current == LayoutDirection.Rtl
    val rim = Brush.verticalGradient(listOf(colors.onSurface.copy(alpha = if (dark) 0.22f else 0.10f), colors.onSurface.copy(alpha = 0.06f)))
    val edge = Brush.verticalGradient(listOf(colors.onSurface.copy(alpha = if (dark) 0.16f else 0.02f), colors.onSurface.copy(alpha = 0.04f)))
    Box(
        modifier
            .graphicsLayer {
                scaleX = 1f + 0.015f * lift.value
                scaleY = 1f + 0.04f * lift.value
            }
            .shadow(10.dp, CircleShape, ambientColor = colors.scrim.copy(alpha = 0.4f), spotColor = colors.scrim.copy(alpha = 0.4f))
            .clip(CircleShape)
            .onGloballyPositioned { origin = it.positionInRoot() }
            .drawBehind {
                if (glass) {
                    val radius = 24.dp.toPx()
                    blur.renderEffect = if (Build.VERSION.SDK_INT >= 33 && pane != null) pane.effect(size, tint, 1.dp.toPx())
                    else BlurEffect(radius, radius, TileMode.Clamp)
                    blur.record { translate(-origin.x, -origin.y) { drawLayer(behind) } }
                    drawLayer(blur)
                }
                if (pane == null) drawRect(tint)
            }
            .border(1.dp, rim, CircleShape)
            // A finger between two tabs is the bar's too, not the row's underneath.
            .draggable(
                slide, if (upright) Orientation.Vertical else Orientation.Horizontal,
                reverseDirection = mirrored,
                onDragStarted = { from ->
                    val along = if (upright) from.y else from.x
                    val place = (along - insetPx) / step - 0.5f
                    finger = (if (mirrored) tabs.lastIndex - place else place).coerceIn(0f, tabs.lastIndex.toFloat())
                    sliding = true
                },
                onDragStopped = { onSelect(finger.roundToInt()); sliding = false },
            )
            .graphicsLayer {
                val up = lift.value
                if (Build.VERSION.SDK_INT >= 33 && lens != null && up > 0.01f) {
                    val pill = Size(item.width.toPx() * grown(up, at.velocity, !upright), item.height.toPx() * grown(up, at.velocity, upright))
                    val along = at.value * step
                    val x = (INSET + item.width / 2).toPx() + if (upright) 0f else along
                    val y = (INSET + item.height / 2).toPx() + if (upright) along else 0f
                    renderEffect = lens.effect(Offset(if (mirrored) size.width - x else x, y), pill, up)
                }
            }
            .padding(INSET),
    ) {
        Box(
            Modifier.offset {
                val by = (at.value * step).roundToInt()
                if (upright) IntOffset(0, by) else IntOffset(by, 0)
            }.size(item).graphicsLayer {
                scaleX = grown(lift.value, at.velocity, !upright)
                scaleY = grown(lift.value, at.velocity, upright)
                alpha = 1f - 0.35f * lift.value
            }.background(colors.secondaryContainer.copy(alpha = if (pane != null) 0.86f else 1f), CircleShape).border(1.dp, edge, CircleShape),
        )
        val items = @Composable {
            tabs.forEachIndexed { index, tab ->
                val on = index == selected
                val color = if (index == shown) colors.onSecondaryContainer else colors.onSurfaceVariant
                Column(
                    Modifier.size(item).clip(CircleShape).selectable(
                        on, touches[index], ripple(), role = Role.Tab,
                    ) {
                        if (!on) haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                        onSelect(index)
                    },
                    verticalArrangement = Arrangement.spacedBy(2.dp, Alignment.CenterVertically),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Icon(painterResource(if (index == shown) tab.filled else tab.icon), null, Modifier.size(22.dp), tint = color)
                    Text(stringResource(tab.label), color = color, style = MaterialTheme.typography.labelSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        // As in Material's own bar the labels stop growing where they would no longer fit.
        val density = LocalDensity.current
        CompositionLocalProvider(LocalDensity provides Density(density.density, density.fontScale.coerceAtMost(1.15f))) {
            if (upright) Column(Modifier.selectableGroup()) { items() } else Row(Modifier.selectableGroup()) { items() }
        }
    }
}
