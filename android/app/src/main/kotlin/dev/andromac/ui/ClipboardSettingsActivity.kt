// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import dev.andromac.BuildConfig
import dev.andromac.R
import dev.andromac.core.Store
import dev.andromac.feature.CopyWatcher
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.theme.setAndroMacContent

/** Clipboard detail settings. Split out so the main screen stays uncluttered. */
class ClipboardSettingsActivity : ComponentActivity() {

    private lateinit var store: Store
    private var autoPaste by mutableStateOf(false)
    private var notify by mutableStateOf(false)
    private var sensitive by mutableStateOf(false)
    /** Bumped on return: the auto-send state lives outside this screen. */
    private var tick by mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        autoPaste = store.clipboardAutoPaste
        notify = store.clipboardNotify
        sensitive = store.clipboardSkipSensitive
        setAndroMacContent {
            val autoSend = tick.let { autoSendSummary() }
            AndroMacScaffold(stringResource(R.string.clip_title), onBack = ::finish) {
                item { SectionHeader(stringResource(R.string.clip_section_incoming)) }
                item {
                    GroupCard {
                        item { SwitchRow(stringResource(R.string.clip_auto_paste), autoPaste, { autoPaste = it; store.clipboardAutoPaste = it }, subtitle = stringResource(R.string.clip_auto_paste_note)) }
                        // With auto-paste off, the notification is the only way in: it must not be turned off.
                        item { SwitchRow(stringResource(R.string.clip_notify), notify, { notify = it; store.clipboardNotify = it }, subtitle = stringResource(R.string.clip_notify_note), enabled = autoPaste) }
                    }
                }
                item { SectionHeader(stringResource(R.string.clip_section_outgoing)) }
                item {
                    GroupCard {
                        if (!BuildConfig.FROM_PLAY) item {
                            NavRow(stringResource(R.string.clip_auto_send), subtitle = stringResource(autoSend)) {
                                startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                            }
                        }
                        item { SwitchRow(stringResource(R.string.clip_sensitive), sensitive, { sensitive = it; store.clipboardSkipSensitive = it }, subtitle = stringResource(R.string.clip_sensitive_note)) }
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
