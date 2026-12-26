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
import dev.andromac.R
import dev.andromac.core.SharedSetting
import dev.andromac.core.Store
import dev.andromac.feature.SettingsSync
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.FeatureIntro
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.components.Way
import dev.andromac.ui.onSharedChange
import dev.andromac.ui.setup.Permission
import dev.andromac.ui.setup.permissionRows
import dev.andromac.ui.theme.setAndroMacContent

/** File transfer: on/off, and whether an offer from the paired Mac is saved without asking. */
class FileSettingsActivity : ComponentActivity() {

    private var enabled by mutableStateOf(false)
    private var auto by mutableStateOf(false)
    private var tick by mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val store = Store(this)
        auto = store.fileAutoAccept
        onSharedChange(store) { enabled = store.fileTransfer }
        setAndroMacContent {
            AndroMacScaffold(stringResource(R.string.file_title), onBack = ::finish) {
                item { FeatureIntro(R.drawable.ic_folder, R.string.file_intro, way = Way.BOTH) }
                item {
                    GroupCard {
                        item { SwitchRow(stringResource(R.string.file_enable), enabled, { enabled = it; SettingsSync.set(store, SharedSetting.FILES, it) }) }
                        item {
                            SwitchRow(
                                stringResource(R.string.file_auto_accept), auto, { auto = it; store.fileAutoAccept = it },
                                subtitle = stringResource(R.string.file_auto_accept_note), enabled = enabled,
                            )
                        }
                    }
                }
                // Asking needs a notification to ask in.
                if (enabled && !auto) item { GroupCard { permissionRows(listOf(Permission.POST_NOTIFICATIONS), tick) } }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        tick++
    }
}
