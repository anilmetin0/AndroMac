// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Button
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
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.StepRow
import dev.andromac.ui.theme.setAndroMacContent

/** How far the way in from outside is set up. AndroMac has no relay: a VPN of the user's own is the way. */
class AwayState(val vpn: Boolean, val macAddress: String?, val connected: Boolean) {
    val ready get() = vpn && macAddress != null
}

fun Context.awayState(store: Store): AwayState {
    val mac = store.activeMac
    // Tailscale's own ranges. A home router hands out private IPv6 too, which says nothing here.
    fun overlay(host: String?) = host?.let(NetworkInfo::reachableAddress)?.second
        ?.let { NetworkInfo.isOverlayAddress(it) && (it.address.size == 4 || host.startsWith("fd7a:115c:a1e0:")) } == true
    val last = store.lastEndpoint?.let(NetworkInfo::parseLastEndpoint)?.host
    return AwayState(
        vpn = hasVpn(),
        // An address typed by hand counts: it may be a name only the VPN knows.
        macAddress = mac?.addresses?.addresses?.firstOrNull(::overlay) ?: mac?.manualAddress,
        connected = Link.isConnected && (overlay(last) || hasVpn() && lanIpv4() == null),
    )
}

/** Settings → Away from home: three steps, each showing whether it is done. */
class AwayActivity : ComponentActivity() {
    private lateinit var store: Store
    private var state by mutableStateOf<AwayState?>(null)
    private val listener: (Link.State) -> Unit = { runOnUiThread { state = awayState(store) } }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        setAndroMacContent {
            val away = state ?: return@setAndroMacContent
            AndroMacScaffold(stringResource(R.string.help_away), onBack = ::finish) {
                item { NoteText(stringResource(R.string.away_intro)) }
                item {
                    GroupCard {
                        item {
                            StepRow(away.vpn, stringResource(R.string.away_step_app),
                                stringResource(if (away.vpn) R.string.away_step_app_on else R.string.away_step_app_note))
                        }
                        item {
                            StepRow(away.macAddress != null, stringResource(R.string.away_step_mac),
                                away.macAddress ?: stringResource(R.string.away_step_mac_note))
                        }
                        item {
                            StepRow(away.connected, stringResource(R.string.away_step_go),
                                stringResource(if (away.connected) R.string.away_step_go_on else R.string.away_step_go_note))
                        }
                    }
                }
                if (!away.vpn) item {
                    val tailscale = packageManager.getLaunchIntentForPackage(TAILSCALE)
                    Button(onClick = { openTailscale(tailscale) }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(if (tailscale != null) R.string.away_open else R.string.away_get))
                    }
                }
                item { SectionHeader(stringResource(R.string.away_help)) }
                item { NoteText(stringResource(R.string.away_help_steps)) }
            }
        }
    }

    private fun openTailscale(app: Intent?) {
        val page = Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$TAILSCALE"))
        val _ = runCatching { startActivity(app ?: page) }
    }

    override fun onResume() {
        super.onResume()
        state = awayState(store)        // back from the VPN app
    }

    override fun onStart() { super.onStart(); Link.addListener(listener) }
    override fun onStop() { Link.removeListener(listener); super.onStop() }

    private companion object { const val TAILSCALE = "com.tailscale.ipn" }
}
