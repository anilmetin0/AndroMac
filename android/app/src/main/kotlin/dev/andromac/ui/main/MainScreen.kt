// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.main

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.animation.core.spring
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.core.Protocol
import dev.andromac.feature.ClipHistory
import dev.andromac.ui.setup.ConnectionGuide
import dev.andromac.ui.setup.GuideState
import dev.andromac.ui.setup.Permission
import dev.andromac.ui.components.ActionTile
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.CardButton
import dev.andromac.ui.components.CardState
import dev.andromac.ui.components.ConnectionCard
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.IconBox
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.ReleaseNotes
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SegmentRow
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.components.compactTextLayout
import dev.andromac.ui.theme.AndroMacSpacing
import kotlinx.coroutines.delay

/** What the home screen shows; [dev.andromac.ui.HomeActivity] rebuilds it whenever something changes. */
data class MainUiState(
    val card: CardState,
    /** Tapping the card opens the Macs (connected) or connects (not), once any Mac is saved. */
    val cardClickable: Boolean,
    val connected: Boolean,
    /** The connected Mac takes volume and trackpad commands. */
    val canControl: Boolean,
    val missingPermissions: List<Permission>,
    val updateBody: String?,
    /** The version this phone was just updated to. */
    val updatedTo: String?,
    /** The connected Mac runs another AndroMac release: which side is behind, said in one line. */
    val versionMismatch: String?,
    /** Only while unpaired. */
    val guide: GuideState?,
    val notifications: Boolean,
    val clipboard: Boolean,
    /** The last few copies, newest first. */
    val recent: List<ClipHistory.Entry>,
    /** What the Mac plays, and whether it takes the player's buttons from here. */
    val track: Protocol.MacTrack?,
    val canPlay: Boolean,
    val canSendClip: Boolean,
    /** Paired with file transfer on; offline the files wait in the queue for the Mac. */
    val canSendFiles: Boolean,
)

class MainActions(
    val onHelp: () -> Unit,
    val onSettings: () -> Unit,
    val onCardClick: () -> Unit,
    val onPrimary: () -> Unit,
    val onControl: () -> Unit,
    val onDisconnect: () -> Unit,
    val onGrant: (Permission) -> Unit,
    val onDismissPermissions: () -> Unit,
    val onUpdate: () -> Unit,
    val onChanges: () -> Unit,
    val onVersionMismatch: () -> Unit,
    val onNotifications: (Boolean) -> Unit,
    val onClipboard: (Boolean) -> Unit,
    val onPlayer: (key: String) -> Unit,
    val onCopy: (ClipHistory.Entry) -> Unit,
    val onHistory: () -> Unit,
    val onSendClip: () -> Unit,
    val onSendFiles: () -> Unit,
)

@Composable
fun MainScreen(ui: MainUiState, actions: MainActions) {
    // A card that comes or goes moves the rows below it. The connection card animates its own height
    // instead: the rows then keep to its edge, where a spring of their own came after it.
    val cards = listOf(ui.missingPermissions.size, ui.guide, ui.updateBody, ui.updatedTo, ui.versionMismatch, ui.track != null, ui.recent.size)
    var settled by remember { mutableStateOf(cards) }
    LaunchedEffect(cards) { delay(600); settled = cards }
    val placement = if (cards == settled) null else spring(stiffness = Spring.StiffnessMediumLow, visibilityThreshold = IntOffset.VisibilityThreshold)
    AndroMacScaffold(
        title = stringResource(R.string.app_name),
        onBack = null,
        actions = {
            IconButton(onClick = actions.onHelp) { Icon(painterResource(R.drawable.ic_help), stringResource(R.string.help_title)) }
            IconButton(onClick = actions.onSettings) { Icon(painterResource(R.drawable.ic_settings), stringResource(R.string.settings_title)) }
        },
    ) {
        item(key = "connection", contentType = "connection") {
            ConnectionCard(
                ui.card, onPrimary = actions.onPrimary, modifier = Modifier.animateItem(placementSpec = placement),
                buttons = listOfNotNull(
                    CardButton(stringResource(R.string.control_title), R.drawable.ic_laptop, main = true, actions.onControl).takeIf { ui.canControl },
                    CardButton(stringResource(R.string.disconnect), R.drawable.ic_close, onClick = actions.onDisconnect).takeIf { ui.connected },
                ),
                onClick = if (ui.cardClickable) actions.onCardClick else null,
            )
        }
        if (ui.missingPermissions.isNotEmpty()) item(key = "permissions", contentType = "permissions") { PermissionCard(ui.missingPermissions, actions, Modifier.animateItem(placementSpec = placement)) }
        if (ui.guide != null) item(key = "guide", contentType = "guide") { ConnectionGuide(ui.guide, onHelp = actions.onHelp, Modifier.animateItem(placementSpec = placement)) }
        if (ui.updateBody != null) item(key = "update", contentType = "update") {
            GroupCard(Modifier.animateItem(placementSpec = placement), container = MaterialTheme.colorScheme.secondaryContainer) {
                item { NavRow(stringResource(R.string.update_card_title), subtitle = ui.updateBody, icon = R.drawable.ic_update, onClick = actions.onUpdate) }
            }
        }
        if (ui.updatedTo != null) item(key = "updated", contentType = "update") {
            GroupCard(Modifier.animateItem(placementSpec = placement), container = MaterialTheme.colorScheme.secondaryContainer) {
                item { NavRow(stringResource(R.string.update_done, ui.updatedTo), subtitle = stringResource(R.string.update_done_note), icon = R.drawable.ic_check, onClick = actions.onChanges) }
            }
        }
        if (ui.versionMismatch != null) item(key = "mismatch", contentType = "mismatch") {
            GroupCard(Modifier.animateItem(placementSpec = placement), container = MaterialTheme.colorScheme.secondaryContainer) {
                item { NavRow(stringResource(R.string.version_mismatch_title), subtitle = ui.versionMismatch, icon = R.drawable.ic_update, onClick = actions.onVersionMismatch) }
            }
        }
        if (ui.track != null) item(key = "player", contentType = "player") { GroupCard(Modifier.animateItem(placementSpec = placement)) { item { PlayerRow(ui.track, ui.canPlay, actions.onPlayer) } } }
        item(key = "actions-heading", contentType = "heading") { SectionHeader(stringResource(R.string.home_section_actions), Modifier.animateItem(placementSpec = placement)) }
        item(key = "actions", contentType = "actions") {
            FlowRow(
                Modifier.animateItem(placementSpec = placement), maxItemsInEachRow = if (compactTextLayout()) 1 else 2,
                verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s), horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s),
            ) {
                ActionTile(
                    stringResource(R.string.sync_clipboard), R.drawable.ic_send, actions.onSendClip,
                    Modifier.weight(1f), enabled = ui.canSendClip, description = stringResource(R.string.clip_send_now),
                )
                ActionTile(
                    stringResource(R.string.home_files), R.drawable.ic_folder, actions.onSendFiles,
                    Modifier.weight(1f), enabled = ui.canSendFiles, description = stringResource(R.string.home_send_files),
                )
            }
        }
        item(key = "history-heading", contentType = "heading") { SectionHeader(stringResource(R.string.history_title), Modifier.animateItem(placementSpec = placement)) }
        item(key = "history", contentType = "history") {
            GroupCard(Modifier.animateItem(placementSpec = placement)) {
                for (entry in ui.recent) item { ClipRow(entry) { actions.onCopy(entry) } }
                item {
                    if (ui.recent.isEmpty()) NavRow(stringResource(R.string.history_empty), subtitle = stringResource(R.string.history_empty_hint), icon = R.drawable.ic_clipboard, onClick = actions.onHistory)
                    else NavRow(stringResource(R.string.recent_all), onClick = actions.onHistory)
                }
            }
        }
        item(key = "sync-heading", contentType = "heading") { SectionHeader(stringResource(R.string.section_sync), Modifier.animateItem(placementSpec = placement)) }
        item(key = "sync", contentType = "sync") {
            GroupCard(Modifier.animateItem(placementSpec = placement)) {
                item {
                    SwitchRow(
                        stringResource(R.string.sync_notifications), ui.notifications, actions.onNotifications,
                        subtitle = stringResource(R.string.home_notifications_note), icon = R.drawable.ic_bell,
                    )
                }
                item {
                    SwitchRow(
                        stringResource(R.string.sync_clipboard), ui.clipboard, actions.onClipboard,
                        subtitle = stringResource(R.string.home_clipboard_note), icon = R.drawable.ic_clipboard,
                    )
                }
            }
        }
    }
}

/** What plays on the Mac, with its buttons, as the Mac's panel has the phone's. */
@Composable
private fun PlayerRow(track: Protocol.MacTrack, canPlay: Boolean, onPlayer: (String) -> Unit) {
    SegmentRow(
        leadingContent = if (compactTextLayout()) null else { { IconBox(R.drawable.ic_music) } },
        supportingContent = track.artist.ifEmpty { null }?.let { { Text(it, maxLines = 1, overflow = TextOverflow.Ellipsis) } },
        trailingContent = if (canPlay) {
            {
                Row {
                    IconButton(onClick = { onPlayer("play") }) {
                        Icon(painterResource(if (track.playing) R.drawable.ic_pause else R.drawable.ic_play), stringResource(R.string.control_play))
                    }
                    IconButton(onClick = { onPlayer("next") }) { Icon(painterResource(R.drawable.ic_skip_next), stringResource(R.string.control_next)) }
                }
            }
        } else null,
    ) { Text(track.title, maxLines = 1, overflow = TextOverflow.Ellipsis) }
}

/** One of the last copies: a tap puts it back on this phone's clipboard. */
@Composable
private fun ClipRow(entry: ClipHistory.Entry, onCopy: () -> Unit) {
    val from = stringResource(if (entry.fromMac) R.string.recent_from_mac else R.string.recent_to_mac)
    SegmentRow(
        onClick = onCopy,
        modifier = Modifier.semantics { role = Role.Button },
        leadingContent = {
            Icon(painterResource(if (entry.fromMac) R.drawable.ic_arrow_down else R.drawable.ic_arrow_up), from, tint = MaterialTheme.colorScheme.primary)
        },
        trailingContent = { Icon(painterResource(R.drawable.ic_copy), stringResource(R.string.recent_copy), tint = MaterialTheme.colorScheme.onSurfaceVariant) },
    ) { Text(entry.text.take(200).trim().lineSequence().first(), maxLines = 1, overflow = TextOverflow.Ellipsis) }
}

@Composable
private fun PermissionCard(missing: List<Permission>, actions: MainActions, modifier: Modifier) {
    GroupCard(modifier) {
        block {
            Row(Modifier.padding(start = AndroMacSpacing.l, end = AndroMacSpacing.xs), verticalAlignment = Alignment.CenterVertically) {
                Icon(painterResource(R.drawable.ic_warning), null, tint = MaterialTheme.colorScheme.primary)
                Text(
                    stringResource(R.string.permission_banner_title), style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.weight(1f).padding(start = AndroMacSpacing.l),
                )
                IconButton(onClick = actions.onDismissPermissions) {
                    Icon(painterResource(R.drawable.ic_close), stringResource(R.string.permission_banner_dismiss), tint = MaterialTheme.colorScheme.primary)
                }
            }
        }
        for (permission in missing) item {
            NavRow(stringResource(permission.titleRes), subtitle = stringResource(permission.noteRes), onClick = { actions.onGrant(permission) })
        }
    }
}

/** The update found at launch: the notes, then Install now, Later or Skip this version. */
@Composable
fun UpdateOfferDialog(
    version: String,
    notes: AnnotatedString,
    hasApk: Boolean,
    onInstall: () -> Unit,
    onLater: () -> Unit,
    onSkip: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onLater,
        title = { Text(stringResource(R.string.update_card_title)) },
        text = {
            Column(Modifier.heightIn(max = 360.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
                Text(version, style = MaterialTheme.typography.titleMedium)
                ReleaseNotes(notes)
            }
        },
        confirmButton = {
            TextButton(onClick = onInstall) {
                Text(stringResource(if (hasApk) R.string.update_install_now else R.string.update_open_page))
            }
        },
        dismissButton = {
            FlowRow {
                TextButton(onClick = onSkip) { Text(stringResource(R.string.update_skip)) }
                TextButton(onClick = onLater) { Text(stringResource(R.string.update_later)) }
            }
        },
    )
}

@androidx.compose.ui.tooling.preview.Preview(name = "home, connected", widthDp = 411, heightDp = 891, showSystemUi = false)
@androidx.compose.ui.tooling.preview.Preview(name = "home, tr", widthDp = 411, heightDp = 891, locale = "tr")
@Composable
private fun MainScreenPreview() {
    val noop = {}
    dev.andromac.ui.theme.AndroMacTheme {
        MainScreen(
            MainUiState(
                card = CardState("MacBook Pro", "Connected · 84%", dev.andromac.ui.theme.LocalStatusColors.current.ok, connected = true),
                cardClickable = true, connected = true, canControl = true, missingPermissions = emptyList(), updateBody = null, updatedTo = null, versionMismatch = null, guide = null,
                notifications = true, clipboard = true,
                recent = listOf(ClipHistory.Entry(2, "https://example.com/a/fairly/long/link", true, 0), ClipHistory.Entry(1, "Platform 4, 18:20", false, 0)),
                track = Protocol.MacTrack("Harbour Lights", "The Quiet Coast", true), canPlay = true, canSendClip = true, canSendFiles = false,
            ),
            MainActions(noop, noop, noop, noop, noop, noop, {}, noop, noop, noop, noop, {}, {}, {}, {}, noop, noop, noop),
        )
    }
}
