// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.NetworkInfo
import dev.andromac.core.SharedSetting
import dev.andromac.core.Store
import dev.andromac.feature.SettingsSync
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.FeatureIntro
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.StepRow
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.components.ValueRow
import dev.andromac.ui.components.Way
import dev.andromac.ui.onSharedChange
import dev.andromac.ui.setup.hasVpn
import dev.andromac.ui.setup.lanIpv4
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.setAndroMacContent

/** How far the way in from outside is set up: the switch on the Mac ([remote]), or a VPN of the user's own. */
class AwayState(val remote: Boolean, val vpn: Boolean, val macAddress: String?, val connected: Boolean) {
    val ready get() = remote || vpn && macAddress != null
}

fun Context.awayState(store: Store): AwayState {
    val mac = store.activeMac
    // Tailscale's own ranges. A home router hands out private IPv6 too, which says nothing here.
    fun overlay(host: String?) = host?.let(NetworkInfo::reachableAddress)?.second
        ?.let { NetworkInfo.isOverlayAddress(it) && (it.address.size == 4 || host.startsWith("fd7a:115c:a1e0:")) } == true
    val last = store.lastEndpoint?.let(NetworkInfo::parseLastEndpoint)?.host
    return AwayState(
        remote = store.remoteMac != null,
        vpn = hasVpn(),
        // An address typed by hand counts: it may be a name only the VPN knows.
        macAddress = mac?.addresses?.addresses?.firstOrNull(::overlay) ?: mac?.manualAddress,
        connected = Link.isConnected && !Link.isRemote && (overlay(last) || hasVpn() && lanIpv4() == null),
    )
}

/** Settings → Away from home: the Mac's switch first, then the VPN's three steps, each showing whether it is done. */
class AwayActivity : ComponentActivity() {
    private lateinit var store: Store
    private var state by mutableStateOf<AwayState?>(null)
    private val listener: (Link.State) -> Unit = { runOnUiThread { state = awayState(store) } }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        onSharedChange(store) { state = awayState(store) }
        setAndroMacContent {
            val away = state ?: return@setAndroMacContent
            AndroMacScaffold(stringResource(R.string.help_away), onBack = ::finish) {
                item { FeatureIntro(R.drawable.ic_away, R.string.away_intro, way = Way.BOTH) }
                item { SectionHeader(stringResource(R.string.away_builtin)) }
                item {
                    GroupCard {
                        item {
                            val on = store.shared(SharedSetting.REMOTE).on
                            val status = stringResource(
                                when {
                                    Link.isConnected && Link.isRemote -> R.string.away_remote_connected
                                    away.remote -> R.string.away_remote_on
                                    !store.sharesSettings -> R.string.away_remote_off
                                    on -> R.string.away_remote_waiting
                                    else -> R.string.away_remote_ask
                                }
                            )
                            // With several Macs each has its own switch, on the Mac.
                            if (store.sharesSettings) SwitchRow(
                                stringResource(R.string.away_remote), on, { SettingsSync.set(store, SharedSetting.REMOTE, it) }, subtitle = status,
                            ) else ValueRow(stringResource(R.string.away_remote), status)
                        }
                    }
                }
                item { SectionHeader(stringResource(R.string.away_how)) }
                item {
                    GroupCard {
                        item { ValueRow(stringResource(R.string.away_how_keys), stringResource(R.string.away_how_keys_note)) }
                        item { ValueRow(stringResource(R.string.away_how_path), stringResource(R.string.away_how_path_note)) }
                        item { ValueRow(stringResource(R.string.away_how_server), stringResource(R.string.away_how_server_note)) }
                        item {
                            NavRow(stringResource(R.string.away_how_thanks), subtitle = stringResource(R.string.away_how_thanks_note), outside = true) {
                                view("https://www.iroh.computer")
                            }
                        }
                    }
                }
                item { SectionHeader(stringResource(R.string.away_vpn)) }
                item {
                    GroupCard {
                        item { ValueRow(stringResource(R.string.away_vpn_when), stringResource(R.string.away_vpn_when_note)) }
                        item {
                            StepRow(1, away.vpn, stringResource(R.string.away_step_app),
                                stringResource(if (away.vpn) R.string.away_step_app_on else R.string.away_step_app_note))
                        }
                        item {
                            StepRow(2, away.macAddress != null, stringResource(R.string.away_step_mac),
                                away.macAddress ?: stringResource(R.string.away_step_mac_note))
                        }
                        item {
                            StepRow(3, away.connected, stringResource(R.string.away_step_go),
                                stringResource(if (away.connected) R.string.away_step_go_on else R.string.away_step_go_note))
                        }
                    }
                }
                if (!away.vpn) item {
                    val tailscale = packageManager.getLaunchIntentForPackage(TAILSCALE)
                    FilledTonalButton(
                        onClick = { openTailscale(tailscale) }, shapes = ButtonDefaults.shapes(),
                        modifier = Modifier.fillMaxWidth().heightIn(min = AndroMacSize.bottomAction),
                    ) {
                        Text(stringResource(if (tailscale != null) R.string.away_open else R.string.away_get))
                    }
                }
                item { SectionHeader(stringResource(R.string.away_help)) }
                item {
                    GroupCard {
                        item { ValueRow(stringResource(R.string.away_help_mac), stringResource(R.string.away_help_mac_note)) }
                        item { ValueRow(stringResource(R.string.away_help_split), stringResource(R.string.away_help_split_note)) }
                        item {
                            NavRow(stringResource(R.string.away_help_expiry), subtitle = stringResource(R.string.away_help_expiry_note)) {
                                view("https://console.tailscale.com/admin/machines")
                            }
                        }
                    }
                }
            }
        }
    }

    private fun openTailscale(app: Intent?) {
        if (app == null) return view("https://play.google.com/store/apps/details?id=$TAILSCALE")
        // Tailscale's own switch for other apps. It connects if it was set up before; its screen shows the rest.
        sendBroadcast(Intent("$TAILSCALE.CONNECT_VPN").setClassName(TAILSCALE, "$TAILSCALE.IPNReceiver"))
        val _ = openOutside(app)
    }

    private fun view(page: String) {
        val _ = openOutside(Intent(Intent.ACTION_VIEW, Uri.parse(page)))
    }

    override fun onResume() {
        super.onResume()
        state = awayState(store)        // back from the VPN app
    }

    override fun onStart() { super.onStart(); Link.addListener(listener) }
    override fun onStop() { Link.removeListener(listener); super.onStop() }

    private companion object { const val TAILSCALE = "com.tailscale.ipn" }
}
