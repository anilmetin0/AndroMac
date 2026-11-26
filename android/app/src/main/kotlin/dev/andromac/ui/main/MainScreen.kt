package dev.andromac.ui.main

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.ui.ConnectionGuide
import dev.andromac.ui.GuideState
import dev.andromac.ui.Permission
import dev.andromac.ui.components.CardState
import dev.andromac.ui.components.ConnectionCard
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.ReleaseNotes
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.ToggleTile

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
    Scaffold(
        containerColor = MaterialTheme.colorScheme.surface,
        topBar = {
            Row(
                Modifier.fillMaxWidth().statusBarsPadding().padding(start = 24.dp, end = 12.dp, top = 12.dp, bottom = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    stringResource(R.string.app_name),
                    style = MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.SemiBold),
                    modifier = Modifier.weight(1f),
                )
                IconButton(onClick = actions.onHelp) { Icon(painterResource(R.drawable.ic_info), stringResource(R.string.help_title)) }
                IconButton(onClick = actions.onSettings) { Icon(painterResource(R.drawable.ic_settings), stringResource(R.string.settings_title)) }
            }
        },
    ) { inner ->
        LazyColumn(
            contentPadding = PaddingValues(
                start = 16.dp, end = 16.dp, top = inner.calculateTopPadding() + 8.dp, bottom = inner.calculateBottomPadding() + 24.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            item {
                ConnectionCard(
                    ui.card, onPrimary = actions.onPrimary, onSecondary = actions.onDisconnect,
                    onClick = if (ui.cardClickable) actions.onCardClick else null,
                )
            }
            ui.updateBody?.let { body ->
                item {
                    GroupCard(container = MaterialTheme.colorScheme.secondaryContainer) {
                        NavRow(stringResource(R.string.update_card_title), subtitle = body, onClick = actions.onUpdate)
                    }
                }
            }
            if (ui.missingPermissions.isNotEmpty()) item { PermissionCard(ui.missingPermissions, actions) }
            if (ui.guide != null) item { ConnectionGuide(ui.guide, onHelp = actions.onHelp) }
            item {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionHeader(stringResource(R.string.section_sync))
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            ToggleTile(stringResource(R.string.sync_battery), ui.battery, actions.onBattery, Modifier.weight(1f))
                            ToggleTile(stringResource(R.string.sync_clipboard), ui.clipboard, actions.onClipboard, Modifier.weight(1f))
                        }
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            ToggleTile(stringResource(R.string.sync_notifications), ui.notifications, actions.onNotifications, Modifier.weight(1f))
                            ToggleTile(stringResource(R.string.sync_media), ui.media, actions.onMedia, Modifier.weight(1f))
                        }
                    }
                }
            }
            item {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionHeader(stringResource(R.string.section_clipboard))
                    GroupCard {
                        Row(
                            Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = actions.onHistory)
                                .heightIn(min = 64.dp).padding(start = 20.dp, end = 8.dp, top = 8.dp, bottom = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    ui.clipPreview, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis,
                                    style = MaterialTheme.typography.bodyLarge,
                                )
                                Text(
                                    stringResource(R.string.history_title), style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            if (ui.canSendClip) {
                                IconButton(onClick = actions.onSendClip) {
                                    Icon(painterResource(R.drawable.ic_send), stringResource(R.string.clip_send_now), tint = MaterialTheme.colorScheme.primary)
                                }
                            } else {
                                Icon(painterResource(R.drawable.ic_chevron), null, Modifier.padding(end = 12.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PermissionCard(missing: List<Permission>, actions: MainActions) {
    GroupCard(container = MaterialTheme.colorScheme.errorContainer) {
        Row(Modifier.padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(painterResource(R.drawable.ic_warning), null, tint = MaterialTheme.colorScheme.onErrorContainer)
            Text(
                stringResource(R.string.permission_banner_title), style = MaterialTheme.typography.titleMedium,
                color = MaterialTheme.colorScheme.onErrorContainer,
                modifier = Modifier.weight(1f).padding(start = 16.dp),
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
            Column(Modifier.heightIn(max = 360.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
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
