// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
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

/**
 * A one-tap action on the home screen: an icon and a one-word label in a tonal tile. Disabled it
 * turns grey and stops taking taps, but the label stays readable. [description] is what TalkBack
 * says, since the short label leans on the section title.
 */
@Composable
fun ActionTile(
    label: String,
    @DrawableRes icon: Int,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    description: String = label,
) {
    val colors = MaterialTheme.colorScheme
    val touch = remember { MutableInteractionSource() }
    val pressed by touch.collectIsPressedAsState()
    // Pressed corners tighten, as on Material's own buttons.
    val corner by animateDpAsState(if (pressed) 8.dp else 20.dp, MaterialTheme.motionScheme.fastSpatialSpec(), label = "corner")
    Surface(
        onClick = onClick,
        enabled = enabled,
        color = if (enabled) colors.secondaryContainer else colors.surfaceContainerHigh,
        contentColor = if (enabled) colors.onSecondaryContainer else colors.onSurfaceVariant,
        shape = RoundedCornerShape(corner.coerceAtLeast(0.dp)),
        interactionSource = touch,
        modifier = modifier.heightIn(min = AndroMacSize.actionTile).semantics { contentDescription = description; role = Role.Button },
    ) {
        Row(
            Modifier.padding(horizontal = AndroMacSpacing.l, vertical = AndroMacSpacing.m).clearAndSetSemantics {},
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.m),
        ) {
            Icon(painterResource(icon), null, Modifier.size(AndroMacSize.icon))
            Text(label, style = MaterialTheme.typography.titleSmall)
        }
    }
}
