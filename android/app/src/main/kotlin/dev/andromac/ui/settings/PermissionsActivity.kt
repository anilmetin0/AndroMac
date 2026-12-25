// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.feature.CallBridge
import dev.andromac.feature.SmsBridge
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.setup.Permission
import dev.andromac.ui.setup.explainGreyedOut
import dev.andromac.ui.setup.onPermissionsResult
import dev.andromac.ui.setup.permissionRows
import dev.andromac.ui.theme.setAndroMacContent

/**
 * Every permission with its live state, grouped as Required, Recommended and Optional. The main
 * screen shows only the required ones that are missing; this screen is the full list, so a user
 * can see what was granted and where to revoke it.
 */
class PermissionsActivity : ComponentActivity() {

    private var tick by mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setAndroMacContent {
            AndroMacScaffold(stringResource(R.string.permissions_title), onBack = ::finish) {
                for ((kind, label) in listOf(
                    Permission.Kind.REQUIRED to R.string.permission_required,
                    Permission.Kind.RECOMMENDED to R.string.permission_recommended,
                    Permission.Kind.OPTIONAL to R.string.permission_optional,
                )) {
                    item { SectionHeader(stringResource(label)) }
                    item { GroupCard { permissionRows(Permission.current(kind), tick) } }
                }
            }
        }
    }

    /** States are re-read on return: the grant happens in Settings or a system dialog. */
    override fun onResume() {
        super.onResume()
        tick++
        CallBridge.settingChanged()
        SmsBridge.settingChanged()
        val _ = explainGreyedOut()
    }

    @Deprecated("Deprecated in Java")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        @Suppress("DEPRECATION")
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        onPermissionsResult(permissions, grantResults)
        tick++
    }
}
