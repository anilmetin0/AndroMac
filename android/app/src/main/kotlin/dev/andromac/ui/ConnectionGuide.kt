// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkCapabilities.TRANSPORT_ETHERNET
import android.net.NetworkCapabilities.TRANSPORT_VPN
import android.net.NetworkCapabilities.TRANSPORT_WIFI
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.StepRow
import dev.andromac.ui.theme.AndroMacSpacing
import java.net.Inet4Address

/**
 * The connection guide, on the main screen while unpaired and as the last step of the setup
 * flow. Every step shows its LIVE state: which step is stuck, rather than "cannot connect".
 */
data class GuideState(
    val macSeen: Boolean,
    val macText: String,
    val wifiOk: Boolean,
    val wifiText: String,
    val ready: Boolean,
    val readyText: String,
)

fun Context.guideState(): GuideState {
    val macSeen = Link.macSeenOnNetwork
    val ip = lanIpv4()
    val ready = macSeen && ip != null
    return GuideState(
        macSeen = macSeen,
        macText = getString(if (macSeen) R.string.onboarding_step1_found else R.string.onboarding_step1_missing),
        wifiOk = ip != null,
        wifiText = if (ip != null) getString(R.string.onboarding_step2_ok, ip) else getString(R.string.onboarding_step2_none),
        ready = false,
        readyText = getString(if (ready) R.string.onboarding_step3_ready else R.string.onboarding_step3_waiting),
    )
}

/**
 * This phone's IPv4 address on Wi-Fi or Ethernet, for example "192.168.1.42", or null on neither:
 * the private address a carrier hands out on mobile data is no local network.
 *
 * Shown in the guide and in Help: the most common reason for a failed connection is that the phone
 * and the Mac are on DIFFERENT networks. Seeing both addresses side by side makes that obvious —
 * reading the Wi-Fi name needs the location permission, reading the IP does not.
 */
fun Context.lanIpv4(): String? {
    val cm = getSystemService(ConnectivityManager::class.java)
    return networks { !it.hasTransport(TRANSPORT_VPN) && (it.hasTransport(TRANSPORT_WIFI) || it.hasTransport(TRANSPORT_ETHERNET)) }
        .firstNotNullOfOrNull { network ->
            cm.getLinkProperties(network)?.linkAddresses.orEmpty().map { it.address }
                .firstOrNull { it is Inet4Address && it.isSiteLocalAddress }?.hostAddress
        }
}

/** A VPN is up, over which the Mac may be reached from mobile data too. */
fun Context.hasVpn(): Boolean = networks { it.hasTransport(TRANSPORT_VPN) }.isNotEmpty()

@Suppress("DEPRECATION")        // allNetworks: one look when a screen draws, with no callback to keep
private fun Context.networks(match: (NetworkCapabilities) -> Boolean): List<Network> {
    val cm = getSystemService(ConnectivityManager::class.java)
    return cm.allNetworks.filter { network -> cm.getNetworkCapabilities(network)?.let(match) == true }
}

/** The page that has the Mac app: short enough to type on the Mac. */
private const val MAC_APP_PAGE = "anilmetin0.github.io/AndroMac"

/** Sends the page's address to the Mac by whatever the phone has: mail, a note, a message to oneself. */
private fun Context.shareMacApp() = startActivity(
    Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "https://$MAC_APP_PAGE/"), null),
)

@Composable
fun ConnectionGuide(state: GuideState, onHelp: () -> Unit, showHeader: Boolean = true) {
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
        if (showHeader) SectionHeader(stringResource(R.string.onboarding_title))
        GroupCard {
            // Whoever started on the phone has nothing on the Mac to open yet.
            if (!state.macSeen) item {
                NavRow(stringResource(R.string.get_mac_app), subtitle = stringResource(R.string.get_mac_app_note, MAC_APP_PAGE), icon = R.drawable.ic_laptop) {
                    context.shareMacApp()
                }
            }
            item { StepRow(1, state.macSeen, stringResource(R.string.onboarding_step1), state.macText) }
            item { StepRow(2, state.wifiOk, stringResource(R.string.onboarding_step2), state.wifiText) }
            item { StepRow(3, state.ready, stringResource(R.string.onboarding_step3), state.readyText) }
            item { NavRow(stringResource(R.string.onboarding_help), icon = R.drawable.ic_help, onClick = onHelp) }
        }
    }
}
