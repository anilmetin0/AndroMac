@file:OptIn(ExperimentalMaterial3ExpressiveApi::class)

package dev.andromac.ui.components

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.ui.theme.AndroMacShapes
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing

/**
 * A sync switch drawn as a tile. Off it is a 16 dp rounded tile, on it morphs to 24 dp corners
 * and the primary colour, with the springs of the theme's motion scheme.
 */
@Composable
fun ToggleTile(
    label: String,
    @DrawableRes icon: Int,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    val motion = MaterialTheme.motionScheme
    val corner by animateDpAsState(if (checked) AndroMacShapes.cardRadius else AndroMacShapes.tileOff, motion.fastSpatialSpec(), label = "corner")
    val container by animateColorAsState(
        if (checked) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surfaceContainerHighest,
        motion.defaultEffectsSpec(), label = "container",
    )
    val content by animateColorAsState(
        if (checked) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface,
        motion.defaultEffectsSpec(), label = "content",
    )
    Surface(
        color = container,
        contentColor = content,
        shape = RoundedCornerShape(corner.coerceAtLeast(0.dp)),
        modifier = modifier
            .heightIn(min = AndroMacSize.toggleTile)
            .toggleable(value = checked, role = Role.Switch, onValueChange = onCheckedChange),
    ) {
        // Icon first, as the system's Quick Settings tiles put it, so the four read at a glance.
        Row(
            Modifier.padding(horizontal = AndroMacSpacing.m, vertical = AndroMacSpacing.s),
            horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(painterResource(icon), null, Modifier.size(AndroMacSize.icon))
            Column(verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.xs)) {
                Text(label, style = MaterialTheme.typography.titleMedium)
                Text(
                    stringResource(if (checked) R.string.tile_on else R.string.summary_off),
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
        }
    }
}
