package dev.andromac.ui.main

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.ui.ConnectionGuide
import dev.andromac.ui.GuideState
import dev.andromac.ui.Permission
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.CardState
import dev.andromac.ui.components.ConnectionCard
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.ReleaseNotes
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.ToggleTile
import dev.andromac.ui.theme.AndroMacSpacing

/** What the home screen shows; [dev.andromac.ui.MainActivity] rebuilds it whenever something changes. */
data class MainUiState(
    val card: CardState,
    /** Tapping the card opens the Macs (connected) or connects (not), once any Mac is saved. */
    val cardClickable: Boolean,
    val missingPermissions: List<Permission>,
    val updateBody: String?,
    /** Only while unpaired. */
    val guide: GuideState?,
    val notifications: Boolean,
    val clipboard: Boolean,
    val media: Boolean,
    val battery: Boolean,
    val clipPreview: String,
    val canSendClip: Boolean,
)

class MainActions(
    val onHelp: () -> Unit,
    val onSettings: () -> Unit,
    val onCardClick: () -> Unit,
    val onPrimary: () -> Unit,
    val onDisconnect: () -> Unit,
    val onGrant: (Permission) -> Unit,
    val onDismissPermissions: () -> Unit,
    val onUpdate: () -> Unit,
    val onNotifications: (Boolean) -> Unit,
    val onClipboard: (Boolean) -> Unit,
    val onMedia: (Boolean) -> Unit,
    val onBattery: (Boolean) -> Unit,
    val onHistory: () -> Unit,
    val onSendClip: () -> Unit,
)

@Composable
fun MainScreen(ui: MainUiState, actions: MainActions) {
    AndroMacScaffold(
        title = stringResource(R.string.app_name),
        onBack = null,
        actions = {
            IconButton(onClick = actions.onHelp) { Icon(painterResource(R.drawable.ic_info), stringResource(R.string.help_title)) }
            IconButton(onClick = actions.onSettings) { Icon(painterResource(R.drawable.ic_settings), stringResource(R.string.settings_title)) }
        },
    ) {
        item {
            ConnectionCard(
                ui.card, onPrimary = actions.onPrimary, onSecondary = actions.onDisconnect,
                onClick = if (ui.cardClickable) actions.onCardClick else null,
            )
        }
        if (ui.missingPermissions.isNotEmpty()) item { PermissionCard(ui.missingPermissions, actions) }
        if (ui.guide != null) item { ConnectionGuide(ui.guide, onHelp = actions.onHelp) }
        item {
            GroupCard {
                ListItem(
                    supportingContent = { Text(ui.clipPreview, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    leadingContent = { Icon(painterResource(R.drawable.ic_clipboard), null) },
                    trailingContent = {
                        if (ui.canSendClip) {
                            IconButton(onClick = actions.onSendClip) {
                                Icon(painterResource(R.drawable.ic_send), stringResource(R.string.clip_send_now))
                            }
                        } else {
                            Icon(painterResource(R.drawable.ic_chevron), null)
                        }
                    },
                    colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    modifier = Modifier.clickable(role = Role.Button, onClick = actions.onHistory),
                ) { Text(stringResource(R.string.history_title)) }
            }
        }
        item {
            Column(verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
                SectionHeader(stringResource(R.string.section_sync))
                Row(horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
                    ToggleTile(stringResource(R.string.sync_battery), R.drawable.ic_battery, ui.battery, actions.onBattery, Modifier.weight(1f))
                    ToggleTile(stringResource(R.string.sync_clipboard), R.drawable.ic_clipboard, ui.clipboard, actions.onClipboard, Modifier.weight(1f))
                }
                Row(horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
                    ToggleTile(stringResource(R.string.sync_notifications), R.drawable.ic_bell, ui.notifications, actions.onNotifications, Modifier.weight(1f))
                    ToggleTile(stringResource(R.string.sync_media), R.drawable.ic_music, ui.media, actions.onMedia, Modifier.weight(1f))
                }
            }
        }
        ui.updateBody?.let { body ->
            item {
                GroupCard(container = MaterialTheme.colorScheme.secondaryContainer) {
                    NavRow(stringResource(R.string.update_card_title), subtitle = body, onClick = actions.onUpdate)
                }
            }
        }
    }
}

@Composable
private fun PermissionCard(missing: List<Permission>, actions: MainActions) {
    GroupCard(container = MaterialTheme.colorScheme.errorContainer) {
        Row(Modifier.padding(start = AndroMacSpacing.l, end = AndroMacSpacing.xs), verticalAlignment = Alignment.CenterVertically) {
            Icon(painterResource(R.drawable.ic_warning), null, tint = MaterialTheme.colorScheme.onErrorContainer)
            Text(
                stringResource(R.string.permission_banner_title), style = MaterialTheme.typography.titleMedium,
                color = MaterialTheme.colorScheme.onErrorContainer,
                modifier = Modifier.weight(1f).padding(start = AndroMacSpacing.l),
            )
            IconButton(onClick = actions.onDismissPermissions) {
                Icon(painterResource(R.drawable.ic_close), stringResource(R.string.permission_banner_dismiss), tint = MaterialTheme.colorScheme.onErrorContainer)
            }
        }
        for (permission in missing) {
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
            Row {
                TextButton(onClick = onSkip) { Text(stringResource(R.string.update_skip)) }
                TextButton(onClick = onLater) { Text(stringResource(R.string.update_later)) }
            }
        },
    )
}
