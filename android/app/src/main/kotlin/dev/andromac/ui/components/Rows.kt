package dev.andromac.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import dev.andromac.R
import dev.andromac.ui.theme.AndroMacShapes
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.LocalStatusColors

/** The small caps-free label above a group of rows. */
@Composable
fun SectionHeader(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        style = MaterialTheme.typography.titleSmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = modifier.padding(start = AndroMacSpacing.inCard, end = AndroMacSpacing.inCard, top = AndroMacSpacing.s).semantics { heading() },
    )
}

/** Rows inside one rounded surface. */
@Composable
fun GroupCard(
    modifier: Modifier = Modifier,
    container: Color = MaterialTheme.colorScheme.surfaceContainer,
    content: @Composable ColumnScope.() -> Unit,
) {
    Surface(
        color = container,
        shape = AndroMacShapes.card,
        modifier = modifier.fillMaxWidth(),
    ) { Column(content = content) }
}

/** Body text between sections: an intro or a footnote. */
@Composable
fun NoteText(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        style = MaterialTheme.typography.bodyMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = modifier.padding(horizontal = AndroMacSpacing.inCard),
    )
}

/** The tinted square a row's icon sits in. */
@Composable
fun IconBox(icon: Int, tint: Color = MaterialTheme.colorScheme.onSecondaryContainer) {
    Box(
        Modifier.size(AndroMacSize.rowIcon).clip(AndroMacShapes.box).background(MaterialTheme.colorScheme.secondaryContainer),
        contentAlignment = Alignment.Center,
    ) { Icon(painterResource(icon), null, tint = tint, modifier = Modifier.size(AndroMacSize.icon)) }
}

private val transparentRow
    @Composable get() = ListItemDefaults.colors(containerColor = Color.Transparent)

/** A row that opens something: [onClick] runs on tap; a chevron closes the row. */
@Composable
fun NavRow(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    subtitleLines: Int = Int.MAX_VALUE,
    icon: Int? = null,
    titleColor: Color = Color.Unspecified,
    chevron: Boolean = true,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    ListItem(
        supportingContent = subtitle?.let { { Text(it, maxLines = subtitleLines, overflow = TextOverflow.Ellipsis) } },
        leadingContent = icon?.let { { IconBox(it) } },
        trailingContent = if (chevron) {
            { Icon(painterResource(R.drawable.ic_chevron), null, tint = MaterialTheme.colorScheme.onSurfaceVariant) }
        } else null,
        colors = transparentRow,
        modifier = modifier
            .alpha(if (enabled) 1f else 0.4f)
            .semantics { text = AnnotatedString(title) }
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick),
    ) { Text(title, color = titleColor, modifier = Modifier.clearAndSetSemantics {}) }
}

/** A row whose whole surface toggles; announced as the switch it is. */
@Composable
fun SwitchRow(
    title: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    icon: Int? = null,
    enabled: Boolean = true,
) {
    ListItem(
        supportingContent = subtitle?.let { { Text(it) } },
        leadingContent = icon?.let { { IconBox(it) } },
        // The row carries the semantics; the switch itself stays out of TalkBack's way.
        trailingContent = { Switch(checked = checked, onCheckedChange = null, enabled = enabled, modifier = Modifier.clearAndSetSemantics {}) },
        colors = transparentRow,
        modifier = modifier
            .alpha(if (enabled) 1f else 0.4f)
            .semantics { text = AnnotatedString(title) }
            .toggleable(value = checked, enabled = enabled, role = Role.Switch, onValueChange = onCheckedChange),
    ) { Text(title, modifier = Modifier.clearAndSetSemantics {}) }
}

/** A label and a value on one line (the connection details). */
@Composable
fun ValueRow(label: String, value: String, modifier: Modifier = Modifier) {
    ListItem(
        trailingContent = { Text(value, color = MaterialTheme.colorScheme.onSurfaceVariant) },
        colors = transparentRow,
        modifier = modifier,
    ) { Text(label) }
}

/** One step of a guide or a permission: a done mark or an open circle, the step, its live state. */
@Composable
fun StepRow(done: Boolean, title: String, subtitle: String?, modifier: Modifier = Modifier) {
    ListItem(
        supportingContent = subtitle?.takeIf { it.isNotEmpty() }?.let { { Text(it) } },
        leadingContent = {
            Icon(
                painterResource(if (done) R.drawable.ic_step_done else R.drawable.ic_step_pending),
                contentDescription = null,
                tint = if (done) LocalStatusColors.current.ok else MaterialTheme.colorScheme.outline,
            )
        },
        colors = transparentRow,
        modifier = modifier,
    ) { Text(title) }
}
