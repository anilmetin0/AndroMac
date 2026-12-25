// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import androidx.compose.animation.AnimatedContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.ListItemShapes
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.SegmentedListItem
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.text
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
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
data class Segment(val shapes: ListItemShapes, val container: Color)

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
 * group gives it (a lone segment outside one). With [onClick] its corners round while it is pressed,
 * as in Android's own Settings.
 */
@Composable
fun SegmentRow(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    enabled: Boolean = true,
    onLongClick: (() -> Unit)? = null,
    onLongClickLabel: String? = null,
    segment: Segment = LocalSegment.current ?: Segment(ListItemDefaults.segmentedShapes(0, 1), MaterialTheme.colorScheme.surfaceContainer),
    leadingContent: (@Composable () -> Unit)? = null,
    trailingContent: (@Composable () -> Unit)? = null,
    supportingContent: (@Composable () -> Unit)? = null,
    verticalAlignment: Alignment.Vertical = Alignment.CenterVertically,
    content: @Composable () -> Unit,
) {
    val colors = ListItemDefaults.segmentedColors(containerColor = segment.container, disabledContainerColor = segment.container)
    if (onClick == null) SegmentedListItem(
        shapes = segment.shapes, colors = colors, modifier = modifier.minimumInteractiveComponentSize(),
        leadingContent = leadingContent, trailingContent = trailingContent, supportingContent = supportingContent,
        verticalAlignment = verticalAlignment, content = content,
    ) else SegmentedListItem(
        onClick = onClick, enabled = enabled, onLongClick = onLongClick, onLongClickLabel = onLongClickLabel,
        shapes = segment.shapes, colors = colors, modifier = modifier,
        leadingContent = leadingContent, trailingContent = trailingContent, supportingContent = supportingContent,
        verticalAlignment = verticalAlignment, content = content,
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

/** What a list shows while it has nothing: its icon, that it is empty, and how it fills. */
@Composable
fun EmptyState(icon: Int, title: String, hint: String) {
    Column(
        Modifier.fillMaxWidth().padding(horizontal = AndroMacSpacing.xl, vertical = 64.dp).semantics(mergeDescendants = true) {},
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s),
    ) {
        IconBox(icon)
        Text(title, Modifier.padding(top = AndroMacSpacing.s), style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center)
        Text(hint, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium, textAlign = TextAlign.Center)
    }
}

/** The tinted circle a row's icon sits in. */
@Composable
fun IconBox(icon: Int, tint: Color = MaterialTheme.colorScheme.onSecondaryContainer) {
    Box(
        Modifier.size(AndroMacSize.rowIcon).clip(CircleShape).background(MaterialTheme.colorScheme.secondaryContainer),
        contentAlignment = Alignment.Center,
    ) { Icon(painterResource(icon), null, tint = tint, modifier = Modifier.size(AndroMacSize.icon)) }
}

/** One thing the app does, in the setup flow and in What's new. */
@Composable
fun FeatureRow(icon: Int, title: Int, text: Int) {
    SegmentRow(
        supportingContent = { Text(stringResource(text)) },
        leadingContent = if (compactTextLayout()) null else ({ IconBox(icon) }),
    ) { Text(stringResource(title)) }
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
    /** Leaves the app, for the browser. */
    outside: Boolean = false,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    SegmentRow(
        supportingContent = subtitle?.let { { Text(it, maxLines = subtitleLines, overflow = TextOverflow.Ellipsis) } },
        leadingContent = if (compactTextLayout()) null else icon?.let { { IconBox(it) } },
        trailingContent = if (chevron && !compactTextLayout()) {
            { Icon(painterResource(if (outside) R.drawable.ic_open else R.drawable.ic_chevron), null, tint = MaterialTheme.colorScheme.onSurfaceVariant) }
        } else null,
        modifier = modifier
            .alpha(if (enabled) 1f else 0.4f)
            .semantics { text = AnnotatedString(title); role = Role.Button },
        onClick = onClick, enabled = enabled,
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
    val haptics = LocalHapticFeedback.current
    SegmentRow(
        supportingContent = subtitle?.let { { Text(it) } },
        leadingContent = if (compactTextLayout()) null else icon?.let { { IconBox(it) } },
        // The row carries the semantics; the switch itself stays out of TalkBack's way.
        trailingContent = {
            Switch(
                checked = checked, onCheckedChange = null, enabled = enabled, modifier = Modifier.clearAndSetSemantics {},
                thumbContent = if (checked) {
                    { Icon(painterResource(R.drawable.ic_check), null, Modifier.size(SwitchDefaults.IconSize)) }
                } else null,
            )
        },
        modifier = modifier
            .alpha(if (enabled) 1f else 0.4f)
            .semantics { text = AnnotatedString(title); role = Role.Switch; toggleableState = ToggleableState(checked) },
        onClick = {
            haptics.performHapticFeedback(if (checked) HapticFeedbackType.ToggleOff else HapticFeedbackType.ToggleOn)
            onCheckedChange(!checked)
        },
        enabled = enabled,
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

/** One step of a guide: its number, or a mark once it is done, the step, its live state. [onClick] helps with it. */
@Composable
fun StepRow(number: Int, done: Boolean, title: String, subtitle: String?, modifier: Modifier = Modifier, onClick: (() -> Unit)? = null) {
    val progress = stringResource(if (done) R.string.step_complete else R.string.step_pending)
    SegmentRow(
        supportingContent = subtitle?.takeIf { it.isNotEmpty() }?.let { { Text(it) } },
        leadingContent = {
            AnimatedContent(done, label = "step") { finished ->
                // As wide as the icons of the rows around it, so that every title starts at one line.
                Box(Modifier.size(AndroMacSize.rowIcon), contentAlignment = Alignment.Center) {
                    if (finished) Icon(painterResource(R.drawable.ic_step_done), null, tint = LocalStatusColors.current.ok)
                    else Box(
                        Modifier.fillMaxSize().clip(CircleShape).background(MaterialTheme.colorScheme.secondaryContainer),
                        contentAlignment = Alignment.Center,
                    ) {
                        // Sized in dp: the circle does not grow with the text size, so its number may not either.
                        val size = with(LocalDensity.current) { 14.dp.toSp() }
                        Text(
                            "$number", Modifier.clearAndSetSemantics {}, MaterialTheme.colorScheme.onSecondaryContainer,
                            style = MaterialTheme.typography.labelLarge.copy(fontSize = size, lineHeight = size),
                        )
                    }
                }
            }
        },
        trailingContent = if (onClick != null && !compactTextLayout()) {
            { Icon(painterResource(R.drawable.ic_chevron), null, tint = MaterialTheme.colorScheme.onSurfaceVariant) }
        } else null,
        onClick = onClick,
        modifier = modifier.semantics(mergeDescendants = true) { stateDescription = progress },
    ) { Text(title) }
}

/** One of a few, chosen in place: the current one is marked and a tap picks. */
@Composable
fun ChoiceDialog(
    title: String, choices: List<Int>, selected: Int, onPick: (Int) -> Unit, onDismiss: () -> Unit,
    /** A line under each choice that says what it does. */
    details: List<Int>? = null,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()).selectableGroup()) {
                choices.forEachIndexed { index, label ->
                    Row(
                        Modifier.fillMaxWidth().selectable(selected = index == selected, role = Role.RadioButton) { onPick(index) }
                            .minimumInteractiveComponentSize().padding(vertical = AndroMacSpacing.xs),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        RadioButton(selected = index == selected, onClick = null)
                        Column(Modifier.padding(start = AndroMacSpacing.l)) {
                            Text(stringResource(label), style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface)
                            details?.let { Text(stringResource(it[index]), style = MaterialTheme.typography.bodyMedium) }
                        }
                    }
                }
            }
        },
        confirmButton = {},
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(android.R.string.cancel)) } },
    )
}
