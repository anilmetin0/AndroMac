// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.app.Activity
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.MacPick
import dev.andromac.core.Store
import dev.andromac.net.Discovery
import dev.andromac.net.LinkService
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing

/**
 * Pair: one dialog that searches, then lists every Mac that answered, and dials
 * only the one the user picks, even when it is the only one. A Mac saved on this phone under the
 * same name is switched to instead of paired again. Search again searches in the same dialog.
 *
 * The browse runs here rather than in the link loop: picking needs a list, not a connection.
 * Known limit: on API 29-33 it can collide with a browse the service runs at the same moment
 * (paired and searching), and a resolve there may fail; Search again covers it.
 *
 * The screen keeps one of these in a state variable while the dialog is up, and drops it to close.
 */
class MacSearch(private val activity: Activity, private val store: Store) {

    /** Null while searching; empty when no Mac answered. */
    var peers by mutableStateOf<List<MacPick.Peer>?>(null)
        private set
    private var open = true

    fun close() { open = false }

    fun search() {
        peers = null
        Thread {
            // One row per Mac: a Mac on two interfaces answers twice under one service name.
            val found = Discovery(activity).browse(settleMs = SETTLE_MS) { it.isNotEmpty() }.distinctBy { it.service }
            Link.macSeenOnNetwork = found.isNotEmpty()
            activity.runOnUiThread {
                if (open && !activity.isFinishing && !activity.isDestroyed) peers = found
            }
        }.start()
    }

    fun pick(peer: MacPick.Peer) {
        val all = peers.orEmpty()
        close()
        // Name and address first. A name alone decides only when no other row carries
        // it: two Macs with one name would otherwise switch to the one not tapped.
        val ip = peer.host.hostAddress
        val saved = store.savedMacs.firstOrNull { it.name == peer.name && it.host == ip }
            ?: store.savedMacs.firstOrNull { it.name == peer.name }
                ?.takeIf { all.count { p -> p.name == peer.name } == 1 }
        if (saved != null) {
            store.activate(saved)
            store.lastEndpoint = "${peer.host.hostAddress}:${peer.port}"
            LinkService.start(activity, LinkService.ACTION_SWITCH)
        } else {
            store.unpairKeepingSaved()
            LinkService.start(activity, LinkService.ACTION_PAIR, peer.service)
        }
    }
}

@Composable
fun MacPickerDialog(search: MacSearch, onDismiss: () -> Unit) {
    val peers = search.peers
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.pair_choose_title)) },
        text = {
            when {
                peers == null -> Row(Modifier.padding(vertical = AndroMacSpacing.s), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.l)) {
                    CircularProgressIndicator(Modifier.size(AndroMacSize.icon), strokeWidth = 3.dp)
                    Text(stringResource(R.string.pair_searching), color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                peers.isEmpty() -> Text(stringResource(R.string.onboarding_step1_missing), color = MaterialTheme.colorScheme.onSurfaceVariant)
                else -> androidx.compose.foundation.layout.Column(Modifier.heightIn(max = 320.dp).verticalScroll(rememberScrollState())) {
                    for (peer in peers) {
                        ListItem(
                            // The address only tells two Macs with the same name apart.
                            supportingContent = if (peers.count { it.name == peer.name } > 1) {
                                { Text(peer.host.hostAddress.orEmpty().substringBefore('%')) }
                            } else null,
                            leadingContent = { Icon(painterResource(R.drawable.ic_laptop), null) },
                            colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                            modifier = Modifier.clickable(role = Role.Button) { search.pick(peer); onDismiss() },
                        ) { Text(peer.name) }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = search::search, enabled = peers != null) { Text(stringResource(R.string.pair_search_again)) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(android.R.string.cancel)) } },
    )
}

/** How long to keep listening after the first Mac answers, so a second one is listed too. */
private const val SETTLE_MS = 1_500L
