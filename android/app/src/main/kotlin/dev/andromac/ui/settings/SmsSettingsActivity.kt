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
import dev.andromac.core.Store
import dev.andromac.feature.SmsBridge
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.FeatureIntro
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.components.Way
import dev.andromac.ui.setup.Permission
import dev.andromac.ui.setup.grant
import dev.andromac.ui.setup.onPermissionsResult
import dev.andromac.ui.setup.permissionRows
import dev.andromac.ui.theme.setAndroMacContent

/**
 * Messages on the Mac: on/off, and the SMS and Contacts access it runs on. Turning it on asks for
 * both; a denial leaves the switch on and the rows below say what is still missing.
 */
class SmsSettingsActivity : ComponentActivity() {

    private lateinit var store: Store
    private var enabled by mutableStateOf(false)
    private var tick by mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        enabled = store.sms
        setAndroMacContent {
            AndroMacScaffold(stringResource(R.string.sms_title), onBack = ::finish) {
                item { FeatureIntro(R.drawable.ic_sms, R.string.sms_intro, way = Way.BOTH) }
                item {
                    GroupCard {
                        item {
                            SwitchRow(stringResource(R.string.sms_enable), enabled, {
                                enabled = it
                                if (it != store.sms) {    // onResume re-reading it is no change
                                    store.sms = it
                                    SmsBridge.settingChanged()        // a live link starts or stops listening now
                                    if (it) grant(listOf(Permission.SMS, Permission.CONTACTS))
                                }
                            }, subtitle = stringResource(R.string.sms_enable_note))
                        }
                    }
                }
                item { SectionHeader(stringResource(R.string.sms_access)) }
                item { GroupCard { permissionRows(listOf(Permission.SMS, Permission.CONTACTS), tick) } }
            }
        }
    }

    /** States are re-read on return: a grant or a revoke happens in a system dialog or Settings. */
    override fun onResume() {
        super.onResume()
        enabled = store.sms
        tick++
        SmsBridge.settingChanged()
    }

    @Deprecated("Deprecated in Java")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        @Suppress("DEPRECATION")
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        onPermissionsResult(permissions, grantResults)
        enabled = store.sms
        tick++
    }
}
