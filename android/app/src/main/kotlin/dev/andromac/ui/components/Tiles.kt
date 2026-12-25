// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.ContinuousCornerShape

/** One action of a [TilePair]. [description] is what TalkBack says, since the short label leans on the page. */
class TileAction(val label: String, @param:DrawableRes val icon: Int, val enabled: Boolean = true, val description: String = label, val onClick: () -> Unit)

/** Two actions side by side, always the same size: a label that takes a second line makes both taller. */
@Composable
fun TilePair(first: TileAction, second: TileAction, modifier: Modifier = Modifier) {
    val tiles = listOf(first, second)
    if (compactTextLayout()) Column(modifier, Arrangement.spacedBy(AndroMacSpacing.s)) {
        for (tile in tiles) ActionTile(tile, Modifier.fillMaxWidth())
    } else Row(modifier.height(IntrinsicSize.Min), Arrangement.spacedBy(AndroMacSpacing.s)) {
        for (tile in tiles) ActionTile(tile, Modifier.weight(1f).fillMaxHeight())
    }
}

/** An icon and a short label in a tonal tile. Disabled it turns grey and stops taking taps, but the label stays readable. */
@Composable
private fun ActionTile(tile: TileAction, modifier: Modifier) {
    val colors = MaterialTheme.colorScheme
    val touch = remember { MutableInteractionSource() }
    val pressed by touch.collectIsPressedAsState()
    // Pressed corners tighten, as on Material's own buttons.
    val corner by animateDpAsState(if (pressed) 8.dp else 20.dp, MaterialTheme.motionScheme.fastSpatialSpec(), label = "corner")
    Surface(
        onClick = tile.onClick,
        enabled = tile.enabled,
        color = if (tile.enabled) colors.secondaryContainer else colors.surfaceContainerHigh,
        contentColor = if (tile.enabled) colors.onSecondaryContainer else colors.onSurfaceVariant,
        shape = ContinuousCornerShape(corner.coerceAtLeast(0.dp)),
        interactionSource = touch,
        modifier = modifier.heightIn(min = AndroMacSize.bottomAction).semantics { contentDescription = tile.description; role = Role.Button },
    ) {
        Row(
            Modifier.padding(AndroMacSpacing.m).clearAndSetSemantics {},
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s, Alignment.CenterHorizontally),
        ) {
            Icon(painterResource(tile.icon), null, Modifier.size(AndroMacSize.icon))
            Text(tile.label, style = MaterialTheme.typography.titleSmall)
        }
    }
}
