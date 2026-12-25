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
import dev.andromac.core.Store
import dev.andromac.feature.CallBridge
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.FeatureIntro
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.Scene
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.setup.Permission
import dev.andromac.ui.setup.grant
import dev.andromac.ui.setup.onPermissionsResult
import dev.andromac.ui.setup.permissionRows
import dev.andromac.ui.theme.setAndroMacContent

/**
 * Calls on the Mac: the recent calls and contacts its Calls page lists, on/off, and the access both
 * that and talking through the Mac run on. As in Messages, a denial leaves the switch on.
 */
class CallSettingsActivity : ComponentActivity() {

    private lateinit var store: Store
    private var enabled by mutableStateOf(false)
    private var tick by mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        enabled = store.calls
        setAndroMacContent {
            AndroMacScaffold(stringResource(R.string.calls_title), onBack = ::finish) {
                item { FeatureIntro(R.drawable.ic_call, R.string.calls_feature_intro, Scene.CALL) }
                // Google Play's build has no call log: what is left is Bluetooth, for talking.
                if (!BuildConfig.FROM_PLAY) item { NoteText(stringResource(R.string.calls_intro)) }
                if (!BuildConfig.FROM_PLAY) item {
                    GroupCard {
                        item {
                            SwitchRow(stringResource(R.string.calls_enable), enabled, {
                                enabled = it
                                if (it != store.calls) {    // onResume re-reading it is no change
                                    store.calls = it
                                    CallBridge.settingChanged()        // a live link starts or stops listening now
                                    if (it) grant(Permission.CALL_LOG)
                                }
                            }, subtitle = stringResource(R.string.calls_enable_note))
                        }
                    }
                }
                item { SectionHeader(stringResource(R.string.sms_access)) }
                item { GroupCard { permissionRows(Permission.current().filter { it == Permission.CALL_LOG || it == Permission.BLUETOOTH_CONNECT }, tick) } }
            }
        }
    }

    /** States are re-read on return: a grant or a revoke happens in a system dialog or Settings. */
    override fun onResume() {
        super.onResume()
        enabled = store.calls
        tick++
        CallBridge.settingChanged()
    }

    @Deprecated("Deprecated in Java")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        @Suppress("DEPRECATION")
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        onPermissionsResult(permissions, grantResults)
        enabled = store.calls
        tick++
    }
}
