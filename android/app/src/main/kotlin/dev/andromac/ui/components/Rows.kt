// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.ListItemShapes
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedListItem
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import dev.andromac.R
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.LocalStatusColors

/** The small caps-free label above a group of rows. */
@Composable
fun SectionHeader(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        style = MaterialTheme.typography.titleMedium,
        color = MaterialTheme.colorScheme.primary,
        modifier = modifier.padding(start = AndroMacSpacing.inCard, end = AndroMacSpacing.inCard, top = AndroMacSpacing.m).semantics { heading() },
    )
}

/** Where a row sits in its group: material3's segmented shape for its place, and the group's colour. */
@Immutable
class Segment(val shapes: ListItemShapes, val container: Color)

private val LocalSegment = staticCompositionLocalOf<Segment?> { null }

/** The rows of one [GroupCard], each added with [item], or with [block] for content that is not a row. */
class GroupScope internal constructor() {
    internal val items = mutableListOf<Pair<Boolean, @Composable () -> Unit>>()

    /** A row that draws its own segment: [NavRow], [SwitchRow], [ValueRow], [StepRow], [SegmentRow]. */
    fun item(content: @Composable () -> Unit) { items += false to content }

    /** Free content (prose, a header, a button): the group gives it the segment's surface. */
    fun block(content: @Composable () -> Unit) { items += true to content }
}

/** Rows as one segmented group: material3 segmented list items with the segmented gap between them. */
@Composable
fun GroupCard(
    modifier: Modifier = Modifier,
    container: Color = MaterialTheme.colorScheme.surfaceContainerLow,
    content: GroupScope.() -> Unit,
) {
    val items = GroupScope().apply(content).items
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ListItemDefaults.SegmentedGap)) {
        items.forEachIndexed { index, (block, item) ->
            val segment = Segment(ListItemDefaults.segmentedShapes(index, items.size), container)
            CompositionLocalProvider(LocalSegment provides segment) {
                if (block) Surface(color = container, shape = segment.shapes.shape, modifier = Modifier.fillMaxWidth()) { item() }
                else item()
            }
        }
    }
}

/**
 * One row of a segmented group: material3's [SegmentedListItem] in the shape its place in the
 * group gives it (a lone segment outside one). [interaction], a click or a toggle, sits inside the
 * clip so its ripple keeps the segment's corners; [modifier] sits outside it.
 */
@Composable
fun SegmentRow(
    modifier: Modifier = Modifier,
    interaction: Modifier = Modifier,
    segment: Segment = LocalSegment.current ?: Segment(ListItemDefaults.segmentedShapes(0, 1), MaterialTheme.colorScheme.surfaceContainer),
    leadingContent: (@Composable () -> Unit)? = null,
    trailingContent: (@Composable () -> Unit)? = null,
    supportingContent: (@Composable () -> Unit)? = null,
    content: @Composable () -> Unit,
) {
    SegmentedListItem(
        shapes = segment.shapes,
        colors = ListItemDefaults.segmentedColors(containerColor = segment.container),
        leadingContent = leadingContent,
        trailingContent = trailingContent,
        supportingContent = supportingContent,
        modifier = modifier.clip(segment.shapes.shape).then(interaction).minimumInteractiveComponentSize(),
        content = content,
    )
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

/** The tinted circle a row's icon sits in. */
@Composable
fun IconBox(icon: Int, tint: Color = MaterialTheme.colorScheme.onSecondaryContainer) {
    Box(
        Modifier.size(AndroMacSize.rowIcon).clip(CircleShape).background(MaterialTheme.colorScheme.secondaryContainer),
        contentAlignment = Alignment.Center,
    ) { Icon(painterResource(icon), null, tint = tint, modifier = Modifier.size(AndroMacSize.icon)) }
}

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
    SegmentRow(
        supportingContent = subtitle?.let { { Text(it, maxLines = subtitleLines, overflow = TextOverflow.Ellipsis) } },
        leadingContent = if (compactTextLayout()) null else icon?.let { { IconBox(it) } },
        trailingContent = if (chevron && !compactTextLayout()) {
            { Icon(painterResource(R.drawable.ic_chevron), null, tint = MaterialTheme.colorScheme.onSurfaceVariant) }
        } else null,
        modifier = modifier
            .alpha(if (enabled) 1f else 0.4f)
            .semantics { text = AnnotatedString(title) },
        interaction = Modifier.clickable(enabled = enabled, role = Role.Button, onClick = onClick),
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
    SegmentRow(
        supportingContent = subtitle?.let { { Text(it) } },
        leadingContent = if (compactTextLayout()) null else icon?.let { { IconBox(it) } },
        // The row carries the semantics; the switch itself stays out of TalkBack's way.
        trailingContent = { Switch(checked = checked, onCheckedChange = null, enabled = enabled, modifier = Modifier.clearAndSetSemantics {}) },
        modifier = modifier
            .alpha(if (enabled) 1f else 0.4f)
            .semantics { text = AnnotatedString(title) },
        interaction = Modifier.toggleable(value = checked, enabled = enabled, role = Role.Switch, onValueChange = onCheckedChange),
    ) { Text(title, modifier = Modifier.clearAndSetSemantics {}) }
}

/** A label above its value so long addresses have the full width (the connection details). */
@Composable
fun ValueRow(label: String, value: String, modifier: Modifier = Modifier) {
    SegmentRow(
        supportingContent = { Text(value, color = MaterialTheme.colorScheme.onSurfaceVariant) },
        modifier = modifier,
    ) { Text(label) }
}

/** One step of a guide or a permission: a done mark or an open circle, the step, its live state. */
@Composable
fun StepRow(done: Boolean, title: String, subtitle: String?, modifier: Modifier = Modifier) {
    val progress = stringResource(if (done) R.string.step_complete else R.string.step_pending)
    SegmentRow(
        supportingContent = subtitle?.takeIf { it.isNotEmpty() }?.let { { Text(it) } },
        leadingContent = {
            Icon(
                painterResource(if (done) R.drawable.ic_step_done else R.drawable.ic_step_pending),
                contentDescription = null,
                tint = if (done) LocalStatusColors.current.ok else MaterialTheme.colorScheme.outline,
            )
        },
        modifier = modifier.semantics(mergeDescendants = true) { stateDescription = progress },
    ) { Text(title) }
}
