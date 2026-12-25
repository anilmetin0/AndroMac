// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import dev.andromac.BuildConfig
import dev.andromac.R
import dev.andromac.core.SharedSetting
import dev.andromac.core.Store
import dev.andromac.feature.CopyWatcher
import dev.andromac.feature.SettingsSync
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.FeatureIntro
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.components.Way
import dev.andromac.ui.onSharedChange
import dev.andromac.ui.setup.Permission
import dev.andromac.ui.theme.setAndroMacContent

/** Clipboard detail settings. Split out so the main screen stays uncluttered. */
class ClipboardSettingsActivity : ComponentActivity() {

    private lateinit var store: Store
    private var on by mutableStateOf(false)
    private var autoPaste by mutableStateOf(false)
    private var notify by mutableStateOf(false)
    private var sensitive by mutableStateOf(false)
    /** Bumped on return: the auto-send state lives outside this screen. */
    private var tick by mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        on = store.syncClipboard
        onSharedChange(store) { on = store.syncClipboard }
        autoPaste = store.clipboardAutoPaste
        notify = store.clipboardNotify
        sensitive = store.clipboardSkipSensitive
        setAndroMacContent {
            val autoSend = tick.let { autoSendSummary() }
            AndroMacScaffold(stringResource(R.string.clip_title), onBack = ::finish) {
                item { FeatureIntro(R.drawable.ic_clipboard, R.string.clip_intro, way = Way.BOTH) }
                item {
                    GroupCard {
                        item { SwitchRow(stringResource(R.string.sync_clipboard), on, { SettingsSync.set(store, SharedSetting.CLIPBOARD, it) }) }
                    }
                }
                item { SectionHeader(stringResource(R.string.clip_section_incoming)) }
                item {
                    GroupCard {
                        item { SwitchRow(stringResource(R.string.clip_auto_paste), autoPaste, { autoPaste = it; store.clipboardAutoPaste = it }, subtitle = stringResource(R.string.clip_auto_paste_note), enabled = on) }
                        // With auto-paste off, the notification is the only way in: it must not be turned off.
                        item { SwitchRow(stringResource(R.string.clip_notify), notify || !autoPaste, { notify = it; store.clipboardNotify = it }, subtitle = stringResource(R.string.clip_notify_note), enabled = on && autoPaste) }
                    }
                }
                item { SectionHeader(stringResource(R.string.clip_section_outgoing)) }
                item {
                    GroupCard {
                        if (!BuildConfig.FROM_PLAY) item {
                            NavRow(stringResource(R.string.clip_auto_send), subtitle = stringResource(autoSend)) {
                                val _ = openOutside(Permission.accessibility(this@ClipboardSettingsActivity))
                            }
                        }
                        item { SwitchRow(stringResource(R.string.clip_sensitive), sensitive, { sensitive = it; store.clipboardSkipSensitive = it }, subtitle = stringResource(R.string.clip_sensitive_note), enabled = on) }
                    }
                }
                item { NoteText(stringResource(R.string.clip_limitation)) }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        autoPaste = store.clipboardAutoPaste
        tick++
    }

    private fun autoSendSummary() = when {
        CopyWatcher.running -> R.string.clip_auto_send_on
        CopyWatcher.isStuck(this) -> R.string.copy_watcher_stuck_body
        else -> R.string.clip_auto_send_off
    }
}
