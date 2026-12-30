// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.setup

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.service.quicksettings.TileService
import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.StepRow
import dev.andromac.ui.settings.openOutside
import dev.andromac.ui.theme.setAndroMacContent

/**
 * What Android wants before a computer may show this screen, step by step, for somebody who has never
 * seen Developer options. Opened when the Mac asks for it (`open_debugging`, PROTOCOL.md).
 */
class ScreenSetupActivity : ComponentActivity() {

    private var developer by mutableStateOf(false)
    private var wireless by mutableStateOf(false)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setAndroMacContent {
            AndroMacScaffold(stringResource(R.string.screen_setup_title), onBack = ::finish) {
                item { NoteText(stringResource(R.string.screen_setup_note)) }
                item {
                    GroupCard {
                        item {
                            StepRow(1, developer, stringResource(R.string.screen_setup_developer), stringResource(when (Build.MANUFACTURER.lowercase()) {
                                "samsung" -> R.string.screen_setup_developer_samsung
                                "xiaomi", "redmi", "poco" -> R.string.screen_setup_developer_xiaomi
                                else -> R.string.screen_setup_developer_note
                            })) { val _ = openOutside(aboutPhone()) }
                        }
                        item {
                            StepRow(2, wireless, stringResource(R.string.mirror_debugging_title), stringResource(R.string.screen_setup_switch_note)) {
                                val _ = openOutside(switchPage(this@ScreenSetupActivity))
                            }
                        }
                        item {
                            StepRow(3, false, stringResource(R.string.screen_setup_scan), stringResource(R.string.screen_setup_scan_note)) {
                                val _ = openOutside(switchPage(this@ScreenSetupActivity))
                            }
                        }
                    }
                }
                item { NoteText(stringResource(R.string.screen_setup_after)) }
                if (Build.MANUFACTURER.equals("samsung", ignoreCase = true)) item { NoteText(stringResource(R.string.screen_setup_samsung)) }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        wireless = wirelessDebugging(this)
        developer = wireless || developerOptions(this) == true
    }

    companion object {
        /** `Settings.Global.ADB_WIFI_ENABLED`, hidden but readable; a later Android 17 answers 0 to every app. */
        const val ADB_WIFI_ENABLED = "adb_wifi_enabled"

        fun wirelessDebugging(context: Context): Boolean = runCatching {
            Settings.Global.getInt(context.contentResolver, ADB_WIFI_ENABLED, 0) == 1
        }.getOrDefault(false)

        /** Null when Android does not say: since version 17 every app is told that they are off. */
        fun developerOptions(context: Context): Boolean? = runCatching {
            Settings.Global.getInt(context.contentResolver, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 0) == 1
        }.getOrDefault(false).takeIf { it || Build.VERSION.SDK_INT < 37 }

        /**
         * The page of Wireless debugging, which has no public link: what a long press on its Quick Settings tile opens.
         * Where that is missing, Developer options, scrolled to it, as Shizuku opens it.
         */
        fun switchPage(context: Context): Intent {
            val tile = if (Build.VERSION.SDK_INT >= 37) "AdbWirelessDebuggingDevelopmentTile" else "DevelopmentTiles\$WirelessDebugging"
            val page = Intent(TileService.ACTION_QS_TILE_PREFERENCES).setPackage(SETTINGS)
                .putExtra(Intent.EXTRA_COMPONENT_NAME, ComponentName(SETTINGS, "$SETTINGS.development.qstile.$tile"))
            return page.takeIf { it.resolveActivity(context.packageManager) != null }
                ?: Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS).putExtra(":settings:fragment_args_key", "toggle_adb_wireless")
        }

        private const val SETTINGS = "com.android.settings"

        private fun aboutPhone() = Intent(Settings.ACTION_DEVICE_INFO_SETTINGS)
            .putExtra(":settings:fragment_args_key", "build_number")
    }
}
