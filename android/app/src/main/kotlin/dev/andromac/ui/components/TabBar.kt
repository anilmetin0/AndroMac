// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import android.os.Build
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.interaction.MutableInteractionSource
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
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.TileMode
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
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import dev.andromac.ui.theme.AndroMacSpacing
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

/** Records what it draws into [layer], which [TabBar] shows blurred. Nothing is recorded where there is no blur. */
fun Modifier.behindTabBar(layer: GraphicsLayer): Modifier = if (Build.VERSION.SDK_INT < 31) this else drawWithContent {
    layer.record { this@drawWithContent.drawContent() }
    drawLayer(layer)
}

/**
 * The app's places, floating over the page on a sheet of glass: what scrolls under it shows blurred.
 * Before Android 12 there is no blur to draw with, and the sheet is solid. [upright] on a wide screen.
 * A tap opens a place, and so does a finger that slides along the bar and lets go over it.
 */
@Composable
fun TabBar(tabs: List<Tab>, selected: Int, onSelect: (Int) -> Unit, behind: GraphicsLayer, upright: Boolean, modifier: Modifier = Modifier) {
    val colors = MaterialTheme.colorScheme
    val haptics = LocalHapticFeedback.current
    val dark = colors.surface.luminance() < 0.5f
    val blur = rememberGraphicsLayer()
    var origin by remember { mutableStateOf(Offset.Zero) }
    val glass = Build.VERSION.SDK_INT >= 31
    val tint = colors.surfaceContainerHigh.copy(alpha = if (!glass) 1f else if (dark) 0.72f else 0.78f)
    val scope = rememberCoroutineScope()
    val at = remember { Animatable(selected.toFloat()) }
    var sliding by remember { mutableStateOf(false) }
    val spring = MaterialTheme.motionScheme.defaultSpatialSpec<Float>()
    LaunchedEffect(selected, sliding) { if (!sliding) at.animateTo(selected.toFloat(), spring) }
    // The place under the pill: its icon fills as the finger passes, before anything opens.
    val shown = if (sliding) at.value.roundToInt() else selected
    val step = with(LocalDensity.current) { (if (upright) ITEM.height else ITEM.width).toPx() }
    val slide = rememberDraggableState { moved ->
        val before = at.value.roundToInt()
        val to = (at.value + moved / step).coerceIn(0f, tabs.lastIndex.toFloat())
        if (to.roundToInt() != before) haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
        scope.launch { at.snapTo(to) }
    }
    val rim = Brush.verticalGradient(listOf(colors.onSurface.copy(alpha = if (dark) 0.22f else 0.10f), colors.onSurface.copy(alpha = 0.06f)))
    Box(
        modifier
            .shadow(10.dp, CircleShape, ambientColor = colors.scrim.copy(alpha = 0.4f), spotColor = colors.scrim.copy(alpha = 0.4f))
            .clip(CircleShape)
            .onGloballyPositioned { origin = it.positionInRoot() }
            .drawBehind {
                if (glass) {
                    val radius = 24.dp.toPx()
                    blur.renderEffect = BlurEffect(radius, radius, TileMode.Clamp)
                    blur.record { translate(-origin.x, -origin.y) { drawLayer(behind) } }
                    drawLayer(blur)
                }
                drawRect(tint)
            }
            .border(1.dp, rim, CircleShape)
            // A finger between two tabs is the bar's, not the row's underneath.
            .selectable(false, remember { MutableInteractionSource() }, null, enabled = false) {}
            .draggable(
                slide, if (upright) Orientation.Vertical else Orientation.Horizontal,
                onDragStarted = { sliding = true },
                onDragStopped = { onSelect(at.value.roundToInt()); sliding = false },
            )
            .padding(INSET),
    ) {
        Box(
            Modifier.offset {
                val by = (at.value * step).roundToInt()
                if (upright) IntOffset(0, by) else IntOffset(by, 0)
            }.size(ITEM).background(colors.secondaryContainer, CircleShape),
        )
        val items = @Composable {
            tabs.forEachIndexed { index, tab ->
                val on = index == selected
                val color = if (index == shown) colors.onSecondaryContainer else colors.onSurfaceVariant
                Column(
                    Modifier.size(ITEM).clip(CircleShape).selectable(
                        on, remember { MutableInteractionSource() }, ripple(), role = Role.Tab,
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
