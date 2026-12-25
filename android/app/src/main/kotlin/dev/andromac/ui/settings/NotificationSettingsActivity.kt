// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.core.SharedSetting
import dev.andromac.core.Store
import dev.andromac.feature.SettingsSync
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.FeatureIntro
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.Scene
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.onSharedChange
import dev.andromac.ui.setup.Permission
import dev.andromac.ui.setup.explainGreyedOut
import dev.andromac.ui.setup.grant
import dev.andromac.ui.setup.permissionRows
import dev.andromac.ui.theme.setAndroMacContent

/** Notification detail settings. Split out so the main screen stays uncluttered. */
class NotificationSettingsActivity : ComponentActivity() {

    private lateinit var store: Store
    private var appFilter by mutableStateOf("")
    private var on by mutableStateOf(false)
    private var silent by mutableStateOf(false)
    private var onlyLocked by mutableStateOf(false)
    private var tick by mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        on = mirrored()
        silent = store.syncSilentNotifications
        onlyLocked = store.onlyWhenLocked
        onSharedChange(store) { on = mirrored() }
        setAndroMacContent {
            AndroMacScaffold(stringResource(R.string.notif_title), onBack = ::finish) {
                item { FeatureIntro(R.drawable.ic_bell, R.string.notif_intro, Scene.BANNER) }
                item {
                    GroupCard {
                        item { SwitchRow(stringResource(R.string.sync_notifications), on, {
                            SettingsSync.set(store, SharedSetting.NOTIFICATIONS, it)
                            if (it) grant(Permission.NOTIFICATION_ACCESS)
                            on = mirrored()
                        }) }
                    }
                }
                item { SectionHeader(stringResource(R.string.sms_access)) }
                item { GroupCard { permissionRows(listOf(Permission.NOTIFICATION_ACCESS), tick) } }
                item { SectionHeader(stringResource(R.string.notif_section_apps)) }
                item {
                    GroupCard {
                        item { NavRow(stringResource(R.string.apps_button), subtitle = appFilter) { startActivity(Intent(this@NotificationSettingsActivity, AppsActivity::class.java)) } }
                    }
                }
                item { SectionHeader(stringResource(R.string.notif_section_which)) }
                item {
                    GroupCard {
                        item { SwitchRow(stringResource(R.string.sync_silent), silent, { silent = it; store.syncSilentNotifications = it }, subtitle = stringResource(R.string.silent_note), enabled = on) }
                        item { SwitchRow(stringResource(R.string.only_when_locked), onlyLocked, { onlyLocked = it; store.onlyWhenLocked = it }, subtitle = stringResource(R.string.only_when_locked_note), enabled = on) }
                    }
                }
                item { NoteText(stringResource(R.string.notif_always_filtered)) }
            }
        }
    }

    /** As on the main screen: without the access nothing is sent, so the switch is off. */
    private fun mirrored() = store.syncNotifications && Permission.NOTIFICATION_ACCESS.granted(this)

    override fun onResume() {
        super.onResume()
        on = mirrored()
        tick++
        appFilter = store.appFilterSummary(this)
        val _ = explainGreyedOut()
    }
}
