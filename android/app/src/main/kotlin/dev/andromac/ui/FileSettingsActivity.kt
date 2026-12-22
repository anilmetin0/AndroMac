// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.core.Store
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.theme.setAndroMacContent

/** File transfer: on/off, and whether an offer from the paired Mac is saved without asking. */
class FileSettingsActivity : ComponentActivity() {

    private var enabled by mutableStateOf(false)
    private var auto by mutableStateOf(false)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val store = Store(this)
        enabled = store.fileTransfer
        auto = store.fileAutoAccept
        setAndroMacContent {
            AndroMacScaffold(stringResource(R.string.file_title), onBack = ::finish) {
                item { NoteText(stringResource(R.string.file_intro)) }
                item { SectionHeader(stringResource(R.string.file_section)) }
                item {
                    GroupCard {
                        item { SwitchRow(stringResource(R.string.file_enable), enabled, { enabled = it; store.fileTransfer = it }, subtitle = stringResource(R.string.file_enable_note)) }
                        item {
                            SwitchRow(
                                stringResource(R.string.file_auto_accept), auto, { auto = it; store.fileAutoAccept = it },
                                subtitle = stringResource(R.string.file_auto_accept_note), enabled = enabled,
                            )
                        }
                    }
                }
            }
        }
    }
}
