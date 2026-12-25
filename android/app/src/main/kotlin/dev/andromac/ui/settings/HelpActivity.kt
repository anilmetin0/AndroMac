// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.NetworkInfo
import dev.andromac.core.Store
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.ValueRow
import dev.andromac.ui.setup.lanIpv4
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.setAndroMacContent

/**
 * Connection help.
 *
 * The top of the screen carries LIVE diagnostics: instead of telling the user "cannot
 * connect" we show which condition is not met. The sections below it are static prose.
 */
class HelpActivity : ComponentActivity() {

    private lateinit var store: Store
    private var diagnostics by mutableStateOf<List<Pair<String, String>>>(emptyList())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        setAndroMacContent {
            AndroMacScaffold(stringResource(R.string.help_title), onBack = ::finish) {
                item { SectionHeader(stringResource(R.string.help_section_state)) }
                item {
                    GroupCard { for ((label, value) in diagnostics) item { ValueRow(label, value) } }
                }
                item { SectionHeader(stringResource(R.string.help_mac_missing)) }
                item { GroupCard { block { Prose(stringResource(R.string.help_mac_missing_steps)) } } }
                item { SectionHeader(stringResource(R.string.help_away)) }
                item { GroupCard { block { Prose(stringResource(R.string.help_away_steps)) } } }
                item { SectionHeader(stringResource(R.string.help_link_drops)) }
                item { GroupCard { block { Prose(stringResource(R.string.help_link_drops_steps)) } } }
                item { SectionHeader(stringResource(R.string.help_notifications_missing)) }
                item { GroupCard { block { Prose(stringResource(R.string.help_notifications_missing_steps)) } } }
                item { SectionHeader(stringResource(R.string.help_notification_access)) }
                item { GroupCard { block { Prose(stringResource(R.string.help_notification_access_steps)) } } }
                item { SectionHeader(stringResource(R.string.help_section_how)) }
                item { GroupCard { block { Prose(stringResource(R.string.help_how_it_works)) } } }
            }
        }
    }

    @androidx.compose.runtime.Composable
    private fun Prose(text: String) {
        Text(text, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(horizontal = AndroMacSpacing.inCard, vertical = AndroMacSpacing.l))
    }

    private val listener: (Link.State) -> Unit = { runOnUiThread { diagnostics = diagnostics() } }

    override fun onStart() {
        super.onStart()
        Link.addListener(listener)
    }

    override fun onStop() {
        Link.removeListener(listener)
        super.onStop()
    }

    override fun onResume() {
        super.onResume()
        diagnostics = diagnostics()
    }

    private fun diagnostics(): List<Pair<String, String>> {
        val ip = lanIpv4()
        val subnet = NetworkInfo.subnetOf(ip)
        val none = getString(R.string.diag_none)
        return listOfNotNull(
            getString(R.string.diag_ip) to (ip ?: getString(R.string.diag_no_network)),
            subnet?.let { getString(R.string.diag_subnet) to "$it.*" },
            getString(R.string.diag_mac_seen) to yesNo(Link.macSeenOnNetwork),
            // The only screen with addresses: the one a bug report or a manual address needs.
            getString(R.string.settings_mac_address) to (store.lastEndpoint ?: store.activeMac?.host?.ifEmpty { null } ?: none),
            getString(R.string.diag_pairing) to (if (store.isPaired) store.pairedName else none),
            getString(R.string.diag_link) to (if (Link.isConnected) getString(R.string.diag_up) else none),
            getString(R.string.diag_version) to versionLabel(),
        )
    }

    private fun yesNo(value: Boolean) =
        getString(if (value) R.string.diag_yes else R.string.diag_no)

}
