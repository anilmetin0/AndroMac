// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.app.LocaleManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import dev.andromac.BuildConfig
import dev.andromac.R
import dev.andromac.core.NetworkInfo
import dev.andromac.core.SharedSetting
import dev.andromac.core.Store
import dev.andromac.feature.SettingsSync
import dev.andromac.feature.UpdateCheck
import dev.andromac.net.LinkService
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.ChoiceDialog
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.IconBox
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SegmentRow
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.components.supportRows
import dev.andromac.ui.theme.ThemeChoice
import dev.andromac.ui.main.Page
import dev.andromac.ui.onSharedChange
import dev.andromac.ui.setup.ConnectionActivity
import dev.andromac.ui.setup.OnboardingActivity
import dev.andromac.ui.setup.Permission
import dev.andromac.ui.setup.grant

/** Settings, in the order and under the names the Mac's use where both have them. */
internal class SettingsPage(activity: ComponentActivity) : Page(activity) {

    private val store = Store(activity)

    /** The one-line summaries and the two switches, read again whenever the screen comes back. */
    private data class Ui(
        val connection: String, val away: String, val notifications: String, val clipboard: String,
        val media: String, val live: Boolean, val liveNote: String, val battery: Boolean, val showMacBattery: Boolean,
        val files: String, val sms: String, val calls: String,
        val permissions: String, val updates: String, val language: String?, val version: String,
    )

    private var ui by mutableStateOf<Ui?>(null)
    private var icon by mutableStateOf(LauncherIcon.current(activity))
    private var theme by mutableStateOf(ThemeChoice.current(store))
    private var activeMac by mutableStateOf<Store.SavedMac?>(null)

    init { activity.onSharedChange(store, ::refresh) }

    @Composable
    override fun Content() {
        val state = ui ?: return
        var editMacAddress by rememberSaveable { mutableStateOf(false) }
        var pickIcon by rememberSaveable { mutableStateOf(false) }
        var pickTheme by rememberSaveable { mutableStateOf(false) }
        var confirmReset by rememberSaveable { mutableStateOf(false) }
        AndroMacScaffold(stringResource(R.string.settings_title), onBack = null) {
            item { SectionHeader(stringResource(R.string.settings_devices)) }
            item {
                GroupCard {
                    item {
                        NavRow(stringResource(R.string.settings_connection), subtitle = state.connection, icon = R.drawable.ic_laptop) {
                            open(ConnectionActivity::class.java)
                        }
                    }
                    item {
                        NavRow(stringResource(R.string.help_away), subtitle = state.away, icon = R.drawable.ic_away) {
                            open(AwayActivity::class.java)
                        }
                    }
                    item {
                        SwitchRow(
                            stringResource(R.string.sync_battery), state.battery, { SettingsSync.set(store, SharedSetting.BATTERY, it) },
                            subtitle = stringResource(R.string.settings_battery_note), icon = R.drawable.ic_phone,
                        )
                    }
                    item {
                        SwitchRow(
                            stringResource(R.string.settings_show_mac_battery), state.showMacBattery,
                            { store.showMacBattery = it; ui = ui?.copy(showMacBattery = it) }, icon = R.drawable.ic_battery,
                        )
                    }
                }
            }
            item { SectionHeader(stringResource(R.string.settings_sync_sharing)) }
            item {
                GroupCard {
                    // Before Android 12 Google Play's build has nothing to set there.
                    if (!BuildConfig.FROM_PLAY || Permission.BLUETOOTH_CONNECT.applies) item { NavRow(stringResource(R.string.calls_title), subtitle = state.calls, icon = R.drawable.ic_call) { open(CallSettingsActivity::class.java) } }
                    if (!BuildConfig.FROM_PLAY) item { NavRow(stringResource(R.string.sms_title), subtitle = state.sms, icon = R.drawable.ic_sms) { open(SmsSettingsActivity::class.java) } }
                    item {
                        NavRow(stringResource(R.string.settings_notifications), subtitle = state.notifications, icon = R.drawable.ic_bell) {
                            open(NotificationSettingsActivity::class.java)
                        }
                    }
                    item {
                        NavRow(stringResource(R.string.settings_clipboard), subtitle = state.clipboard, icon = R.drawable.ic_clipboard) {
                            open(ClipboardSettingsActivity::class.java)
                        }
                    }
                    item { NavRow(stringResource(R.string.settings_files), subtitle = state.files, icon = R.drawable.ic_folder) { open(FileSettingsActivity::class.java) } }
                    item {
                        SwitchRow(
                            stringResource(R.string.settings_live), state.live,
                            { SettingsSync.set(store, SharedSetting.LIVE, it); if (it) activity.grant(Permission.NOTIFICATION_ACCESS) },
                            subtitle = state.liveNote, icon = R.drawable.ic_timer,
                        )
                    }
                    item {
                        NavRow(stringResource(R.string.sync_media), subtitle = state.media, icon = R.drawable.ic_music) { open(MediaSettingsActivity::class.java) }
                    }
                }
            }
            item { SectionHeader(stringResource(R.string.settings_general)) }
            item {
                GroupCard {
                    // In-app language selection arrived with API 33; below that the row has nothing to open.
                    if (Build.VERSION.SDK_INT >= 33) item {
                        NavRow(stringResource(R.string.settings_language), subtitle = state.language, icon = R.drawable.ic_translate) {
                            val _ = activity.openOutside(Intent(Settings.ACTION_APP_LOCALE_SETTINGS, Uri.parse("package:$packageName")))
                        }
                    }
                    // Before Android 12 an app cannot have a theme of its own.
                    if (Build.VERSION.SDK_INT >= 31) item {
                        NavRow(stringResource(R.string.settings_theme), subtitle = stringResource(theme.title), icon = R.drawable.ic_theme) { pickTheme = true }
                    }
                    item {
                        NavRow(stringResource(R.string.settings_icon), subtitle = stringResource(icon.title), icon = R.drawable.ic_palette) { pickIcon = true }
                    }
                    item { NavRow(stringResource(R.string.settings_updates), subtitle = state.updates, icon = R.drawable.ic_update) { open(UpdateSettingsActivity::class.java) } }
                }
            }
            item { SectionHeader(stringResource(R.string.section_app)) }
            item {
                GroupCard {
                    item { NavRow(stringResource(R.string.permissions_title), subtitle = state.permissions, icon = R.drawable.ic_permissions) { open(PermissionsActivity::class.java) } }
                    item {
                        NavRow(stringResource(R.string.settings_privacy), icon = R.drawable.ic_privacy, outside = true) {
                            // A language without a page of its own opens the English one.
                            val page = mapOf("tr" to "gizlilik")[resources.configuration.locales[0].language] ?: "privacy"
                            val _ = activity.openOutside(Intent(Intent.ACTION_VIEW, Uri.parse("https://andromac.dev/$page/")))
                        }
                    }
                }
            }
            item { SectionHeader(stringResource(R.string.settings_help_about)) }
            item {
                GroupCard {
                    item {
                        NavRow(stringResource(R.string.help_title), icon = R.drawable.ic_help) {
                            open(HelpActivity::class.java)
                        }
                    }
                    item {
                        NavRow(stringResource(R.string.settings_setup), subtitle = stringResource(R.string.settings_setup_note), icon = R.drawable.ic_guide) {
                            open(OnboardingActivity::class.java)
                        }
                    }
                    item {
                        NavRow(stringResource(R.string.changes_title), subtitle = stringResource(R.string.changes_note), icon = R.drawable.ic_history) {
                            open(ChangesActivity::class.java)
                        }
                    }
                    item {
                        NavRow(stringResource(R.string.report_title), subtitle = stringResource(R.string.settings_report_note), icon = R.drawable.ic_bug) {
                            open(ReportActivity::class.java)
                        }
                    }
                    item {
                        NavRow(
                            stringResource(R.string.settings_idea), subtitle = stringResource(R.string.settings_idea_note),
                            icon = R.drawable.ic_idea, outside = true,
                        ) { activity.openReleasePage("https://github.com/${UpdateCheck.REPO}/issues/new?template=feature_request.yml") }
                    }
                    item {
                        NavRow(stringResource(R.string.licenses_title), icon = R.drawable.ic_licenses) { open(LicensesActivity::class.java) }
                    }
                    item {
                        SegmentRow(
                            leadingContent = { IconBox(R.drawable.ic_info) },
                            supportingContent = { Text("${state.version}\n${stringResource(R.string.settings_copyright)}") },
                            trailingContent = {
                                IconButton(onClick = { activity.openReleasePage("https://github.com/${UpdateCheck.REPO}") }) {
                                    Icon(painterResource(R.drawable.ic_github), stringResource(R.string.settings_source))
                                }
                            },
                        ) { Text(stringResource(R.string.settings_about)) }
                    }
                }
            }
            item { SectionHeader(stringResource(R.string.support_title)) }
            item { GroupCard { supportRows(activity) } }
            item { SectionHeader(stringResource(R.string.settings_advanced)) }
            item {
                GroupCard {
                    val mac = activeMac
                    item {
                        NavRow(
                            stringResource(R.string.settings_mac_address),
                            subtitle = mac?.manualAddress ?: stringResource(
                                if (mac == null) R.string.settings_mac_address_pair else R.string.settings_mac_address_auto,
                            ),
                            icon = R.drawable.ic_address,
                            enabled = mac != null,
                        ) { editMacAddress = true }
                    }
                    item {
                        NavRow(
                            stringResource(R.string.reset_title), subtitle = stringResource(R.string.reset_summary),
                            icon = R.drawable.ic_reset, titleColor = MaterialTheme.colorScheme.error, chevron = false,
                        ) { confirmReset = true }
                    }
                }
            }
        }
        if (editMacAddress) MacAddressDialog { editMacAddress = false }
        if (Build.VERSION.SDK_INT >= 31 && pickTheme) ChoiceDialog(
            stringResource(R.string.settings_theme), ThemeChoice.entries.map { it.title }, theme.ordinal,
            onPick = { pickTheme = false; theme = ThemeChoice.entries[it].also { choice -> choice.use(activity) } }, onDismiss = { pickTheme = false },
        )
        if (pickIcon) LauncherIconDialog(icon, onPick = {
            pickIcon = false
            icon = it
            LauncherIcon.pick(it)
        }) { pickIcon = false }
        if (confirmReset) AlertDialog(
            onDismissRequest = { confirmReset = false },
            title = { Text(stringResource(R.string.reset_title)) },
            text = { Text(stringResource(R.string.reset_confirm)) },
            confirmButton = {
                TextButton(onClick = { confirmReset = false; Store.resetEverything(activity) }) {
                    Text(stringResource(R.string.reset_action))
                }
            },
            dismissButton = { TextButton(onClick = { confirmReset = false }) { Text(stringResource(android.R.string.cancel)) } },
        )
    }

    /** Summaries are re-read on return: a detail screen may have changed them. */
    @androidx.compose.runtime.Composable
    private fun MacAddressDialog(onClose: () -> Unit) {
        val mac = activeMac ?: return
        var text by rememberSaveable(mac.key) { mutableStateOf(mac.manualAddress.orEmpty()) }
        val knownPort = mac.addresses?.port ?: mac.endpoint?.let(NetworkInfo::parseLastEndpoint)?.port
        val valid = text.isBlank() || NetworkInfo.parseEndpoint(text, knownPort)?.port != null
        AlertDialog(
            onDismissRequest = onClose,
            title = { Text(stringResource(R.string.settings_mac_address)) },
            text = {
                OutlinedTextField(
                    value = text,
                    onValueChange = { text = it },
                    singleLine = true,
                    label = { Text(stringResource(R.string.settings_mac_address_label)) },
                    supportingText = {
                        val hint = if (valid) R.string.settings_mac_address_hint else R.string.settings_mac_address_invalid
                        Text(stringResource(hint))
                    },
                    isError = !valid,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                )
            },
            confirmButton = {
                TextButton(enabled = valid, onClick = {
                    val address = text.trim().ifEmpty { null }
                    onClose()
                    if (address != mac.manualAddress) {
                        store.setManualMacAddress(address)
                        refresh()
                        LinkService.start(activity, LinkService.ACTION_CONNECT)
                    }
                }) { Text(stringResource(R.string.settings_mac_address_save)) }
            },
            dismissButton = {
                TextButton(onClick = onClose) { Text(stringResource(android.R.string.cancel)) }
            },
        )
    }

    override fun onShow() = refresh()

    private fun refresh() {
        activeMac = store.activeMac
        val access = Permission.NOTIFICATION_ACCESS.granted(this)
        ui = Ui(
            connection = if (store.isPaired) store.pairedName else getString(R.string.state_unpaired),
            away = getString(if (awayState(store).ready) R.string.away_ready else R.string.away_set_up),
            // The main switch off says so first: the details below it do nothing then.
            notifications = when {
                !store.syncNotifications -> getString(R.string.summary_off)
                !access -> getString(R.string.notif_summary_allow)
                else -> store.appFilterSummary(activity)
            },
            clipboard = if (!store.syncClipboard) getString(R.string.summary_off) else buildList {
                add(getString(if (store.clipboardAutoPaste) R.string.clip_summary_auto else R.string.clip_summary_notify_only))
                if (store.clipboardSkipSensitive) add(getString(R.string.clip_summary_sensitive))
            }.joinToString(" · "),
            media = getString(when {
                !store.syncMedia -> R.string.summary_off
                !access -> R.string.notif_summary_allow
                else -> R.string.settings_media_note
            }),
            live = store.syncLive,
            liveNote = getString(if (store.syncLive && !access) R.string.notif_summary_allow else R.string.settings_live_note),
            battery = store.syncBattery,
            showMacBattery = store.showMacBattery,
            files = getString(when {
                !store.fileTransfer -> R.string.summary_off
                store.fileAutoAccept -> R.string.file_summary_auto
                else -> R.string.file_summary_ask
            }),
            sms = getString(when {
                !store.sms -> R.string.summary_off
                !Permission.SMS.granted(this) -> R.string.sms_summary_allow
                else -> R.string.sms_summary_on
            }),
            calls = if (BuildConfig.FROM_PLAY) Permission.BLUETOOTH_CONNECT.let {
                if (it.granted(this)) getString(R.string.sms_summary_on) else resources.getQuantityString(R.plurals.permissions_missing, 1, 1)
            } else getString(when {
                !store.calls -> R.string.summary_off
                !Permission.CALL_LOG.granted(this) -> R.string.calls_summary_allow
                else -> R.string.sms_summary_on
            }),
            permissions = Permission.summary(this),
            updates = if (BuildConfig.FROM_PLAY) "Google Play" else if (!store.updateCheck) getString(R.string.summary_off) else activity.updateStatus(store),
            language = if (Build.VERSION.SDK_INT >= 33) {
                val locales = getSystemService(LocaleManager::class.java).applicationLocales
                if (locales.isEmpty) getString(R.string.language_system)
                else locales[0].getDisplayName(locales[0]).replaceFirstChar(Char::uppercase)
            } else null,
            version = getString(R.string.version_footer, versionLabel()),
        )
    }

    private fun open(screen: Class<out android.app.Activity>) = startActivity(Intent(this, screen))
}
