// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.app.LocaleManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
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
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.IconBox
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SegmentRow
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.onSharedChange
import dev.andromac.ui.setup.ConnectionActivity
import dev.andromac.ui.setup.OnboardingActivity
import dev.andromac.ui.setup.Permission
import dev.andromac.ui.setup.WhatsNewActivity
import dev.andromac.ui.theme.setAndroMacContent

/** Settings, in the order and under the names the Mac's use where both have them. */
class SettingsActivity : ComponentActivity() {

    private lateinit var store: Store

    /** The one-line summaries and the two switches, read again whenever the screen comes back. */
    private data class Ui(
        val connection: String, val away: String, val notifications: String, val clipboard: String,
        val media: Boolean, val live: Boolean, val battery: Boolean, val showMacBattery: Boolean,
        val files: String, val sms: String, val calls: String,
        val permissions: String, val updates: String, val language: String?, val version: String,
    )

    private var ui by mutableStateOf<Ui?>(null)
    private var confirmReset by mutableStateOf(false)
    private var icon by mutableStateOf(LauncherIcon.NAVY)
    private var activeMac by mutableStateOf<Store.SavedMac?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        icon = LauncherIcon.current(this)
        setAndroMacContent {
            val state = ui ?: return@setAndroMacContent
            var editMacAddress by rememberSaveable { mutableStateOf(false) }
            var pickIcon by rememberSaveable { mutableStateOf(false) }
            AndroMacScaffold(stringResource(R.string.settings_title), onBack = ::finish) {
                item { SectionHeader(stringResource(R.string.settings_devices)) }
                item {
                    GroupCard {
                        item {
                            NavRow(stringResource(R.string.settings_connection), subtitle = state.connection, icon = R.drawable.ic_laptop) {
                                open(ConnectionActivity::class.java)
                            }
                        }
                        item {
                            NavRow(stringResource(R.string.help_away), subtitle = state.away, icon = R.drawable.ic_wifi) {
                                open(AwayActivity::class.java)
                            }
                        }
                        item {
                            SwitchRow(
                                stringResource(R.string.sync_battery), state.battery, { store.syncBattery = it; BatteryReporter.settingChanged(); ui = ui?.copy(battery = it) },
                                subtitle = stringResource(R.string.settings_battery_note), icon = R.drawable.ic_battery,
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
                        item { NavRow(stringResource(R.string.sms_title), subtitle = state.sms, icon = R.drawable.ic_sms) { open(SmsSettingsActivity::class.java) } }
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
                                { store.syncLive = it; NotificationRelay.liveChanged(); ui = ui?.copy(live = it) },
                                subtitle = stringResource(R.string.settings_live_note), icon = R.drawable.ic_timer,
                            )
                        }
                        item {
                            SwitchRow(stringResource(R.string.sync_media), state.media, {
                                // refresh() moving the switch to a value set on the other screen is no change made here.
                                if (it != store.syncMedia) {
                                    store.syncMedia = it
                                    MediaBridge.settingChanged()      // apply immediately if connected, do not wait for a reconnect
                                }
                                ui = ui?.copy(media = it)
                            }, subtitle = stringResource(R.string.settings_media_note), icon = R.drawable.ic_music)
                        }
                    }
                }
                item { SectionHeader(stringResource(R.string.settings_general)) }
                item {
                    GroupCard {
                        // In-app language selection arrived with API 33; below that the row has nothing to open.
                        if (Build.VERSION.SDK_INT >= 33) item {
                            NavRow(stringResource(R.string.settings_language), subtitle = state.language, icon = R.drawable.ic_language) {
                                startActivity(Intent(Settings.ACTION_APP_LOCALE_SETTINGS, Uri.parse("package:$packageName")))
                            }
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
                        item { NavRow(stringResource(R.string.permissions_title), subtitle = state.permissions, icon = R.drawable.ic_lock) { open(PermissionsActivity::class.java) } }
                        item {
                            NavRow(stringResource(R.string.settings_privacy), icon = R.drawable.ic_info, outside = true) {
                                val page = if (resources.configuration.locales[0].language == "tr") "gizlilik" else "privacy"
                                val _ = runCatching { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://anilmetin0.github.io/AndroMac/$page/"))) }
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
                            NavRow(stringResource(R.string.settings_setup), subtitle = stringResource(R.string.settings_setup_note), icon = R.drawable.ic_replay) {
                                open(OnboardingActivity::class.java)
                            }
                        }
                        item {
                            NavRow(stringResource(R.string.whats_new), icon = R.drawable.ic_update) {
                                open(WhatsNewActivity::class.java)
                            }
                        }
                        item {
                            NavRow(stringResource(R.string.report_title), subtitle = stringResource(R.string.settings_report_note), icon = R.drawable.ic_warning) {
                                open(ReportActivity::class.java)
                            }
                        }
                        item {
                            NavRow(
                                stringResource(R.string.settings_idea), subtitle = stringResource(R.string.settings_idea_note),
                                icon = R.drawable.ic_add, outside = true,
                            ) { openReleasePage("https://github.com/${UpdateCheck.REPO}/issues/new?template=feature_request.yml") }
                        }
                        item {
                            NavRow(stringResource(R.string.licenses_title), icon = R.drawable.ic_copy) { open(LicensesActivity::class.java) }
                        }
                        item {
                            SegmentRow(
                                leadingContent = { IconBox(R.drawable.ic_info) },
                                supportingContent = { Text("${state.version}\n${stringResource(R.string.settings_copyright)}") },
                                trailingContent = {
                                    IconButton(onClick = { openReleasePage("https://github.com/${UpdateCheck.REPO}") }) {
                                        Icon(painterResource(R.drawable.ic_github), stringResource(R.string.settings_source))
                                    }
                                },
                            ) { Text(stringResource(R.string.settings_about)) }
                        }
                    }
                }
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
                                icon = R.drawable.ic_keyboard,
                                enabled = mac != null,
                            ) { editMacAddress = true }
                        }
                        item {
                            NavRow(
                                stringResource(R.string.reset_title), subtitle = stringResource(R.string.reset_summary),
                                icon = R.drawable.ic_delete, titleColor = MaterialTheme.colorScheme.error, chevron = false,
                            ) { confirmReset = true }
                        }
                    }
                }
            }
            if (editMacAddress) MacAddressDialog { editMacAddress = false }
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
                    TextButton(onClick = { confirmReset = false; Store.resetEverything(this@SettingsActivity) }) {
                        Text(stringResource(R.string.reset_action))
                    }
                },
                dismissButton = { TextButton(onClick = { confirmReset = false }) { Text(stringResource(android.R.string.cancel)) } },
            )
        }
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
                        LinkService.start(this@SettingsActivity, LinkService.ACTION_CONNECT)
                    }
                }) { Text(stringResource(R.string.settings_mac_address_save)) }
            },
            dismissButton = {
                TextButton(onClick = onClose) { Text(stringResource(android.R.string.cancel)) }
            },
        )
    }

    override fun onResume() {
        super.onResume()
        refresh()
    }

    private fun refresh() {
        activeMac = store.activeMac
        ui = Ui(
            connection = if (store.isPaired) store.pairedName else getString(R.string.state_unpaired),
            away = getString(if (awayState(store).ready) R.string.away_ready else R.string.away_set_up),
            // The main switch off says so first: the details below it do nothing then.
            notifications = when {
                !store.syncNotifications -> getString(R.string.summary_off)
                !Permission.NOTIFICATION_ACCESS.granted(this) -> getString(R.string.notif_summary_allow)
                else -> store.appFilterSummary(this)
            },
            clipboard = if (!store.syncClipboard) getString(R.string.summary_off) else buildList {
                add(getString(if (store.clipboardAutoPaste) R.string.clip_summary_auto else R.string.clip_summary_notify_only))
                if (store.clipboardSkipSensitive) add(getString(R.string.clip_summary_sensitive))
            }.joinToString(" · "),
            media = store.syncMedia,
            live = store.syncLive,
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
            updates = if (BuildConfig.FROM_PLAY) "Google Play" else if (!store.updateCheck) getString(R.string.summary_off) else updateStatus(store),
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
