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
import dev.andromac.feature.MacPlayerCard
import dev.andromac.feature.SettingsSync
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.FeatureIntro
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.components.Way
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.onSharedChange
import dev.andromac.ui.setup.Permission
import dev.andromac.ui.setup.explainGreyedOut
import dev.andromac.ui.setup.permissionRows
import dev.andromac.ui.theme.setAndroMacContent

/** Music between the two: whether it is shared at all, and what the Mac's does on this phone. */
class MediaSettingsActivity : ComponentActivity() {

    private var on by mutableStateOf(false)
    private var song by mutableStateOf(false)
    private var keys by mutableStateOf(false)
    private var tick by mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val store = Store(this)
        song = store.showMacSong
        keys = store.macVolumeKeys
        onSharedChange(store) { on = store.syncMedia }
        setAndroMacContent {
            AndroMacScaffold(stringResource(R.string.sync_media), onBack = ::finish) {
                item { FeatureIntro(R.drawable.ic_music, R.string.media_intro, way = Way.BOTH) }
                item {
                    GroupCard {
                        item { SwitchRow(stringResource(R.string.media_share), on, { SettingsSync.set(store, SharedSetting.MEDIA, it) }, icon = R.drawable.ic_music) }
                        item {
                            SwitchRow(stringResource(R.string.media_mac_song), song, { song = it; store.showMacSong = it; MacPlayerCard.refresh(this@MediaSettingsActivity) },
                                subtitle = stringResource(R.string.media_mac_song_note), icon = R.drawable.ic_laptop, enabled = on)
                        }
                        item {
                            SwitchRow(stringResource(R.string.media_volume), keys, { keys = it; store.macVolumeKeys = it; MacPlayerCard.refresh(this@MediaSettingsActivity) },
                                subtitle = stringResource(R.string.media_volume_note), icon = R.drawable.ic_volume, enabled = on && song)
                        }
                    }
                }
                item { SectionHeader(stringResource(R.string.sms_access)) }
                item { GroupCard { permissionRows(listOf(Permission.NOTIFICATION_ACCESS), tick) } }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        tick++
        val _ = explainGreyedOut()
    }
}
