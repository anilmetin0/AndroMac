// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.setup

import android.app.Activity
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.MacPick
import dev.andromac.core.Store
import dev.andromac.net.Discovery
import dev.andromac.net.LinkService
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.IconBox
import dev.andromac.ui.components.SegmentRow
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing

/**
 * Pair: one dialog that lists the Macs as they answer, for as long as a browse runs, and dials
 * only the one the user picks, even when it is the only one. A Mac this phone is already paired with
 * is switched to instead of paired again. Search again starts over in the same dialog.
 *
 * The browse runs here rather than in the link loop: picking needs a list, not a connection.
 * Known limit: on API 29-33 it can collide with a browse the service runs at the same moment
 * (paired and searching), and a resolve there may fail; Search again covers it.
 *
 * The screen keeps one of these in a state variable while the dialog is up, and drops it to close.
 */
class MacSearch(private val activity: Activity) {

    var peers by mutableStateOf<List<MacPick.Peer>>(emptyList())
        private set
    var searching by mutableStateOf(false)
        private set
    private var discovery: Discovery? = null
    private val saved = Store(activity).savedMacs

    fun close() {
        discovery?.cancel()
        discovery = null
    }

    fun search() {
        close()
        peers = emptyList()
        searching = true
        val own = Discovery(activity).also { discovery = it }
        fun show(found: List<MacPick.Peer>, done: Boolean) = activity.runOnUiThread {
            if (discovery !== own) return@runOnUiThread
            peers = found
            if (done) searching = false
        }
        Thread {
            val found = own.browse { show(it, done = false); false }
            Link.macSeenOnNetwork = found.isNotEmpty()
            show(found, done = true)
        }.start()
    }

    /** A name proves nothing, so the handshake decides: a saved Mac connects, a new one shows its code. */
    fun pick(peer: MacPick.Peer) {
        close()
        LinkService.start(activity, LinkService.ACTION_PAIR, peer.service)
    }

    /**
     * What tells this Mac from the others: that it was paired before, and its address when another has
     * its name. A name alone is not enough to call it paired: a stranger's Mac may carry the same one.
     */
    fun note(peer: MacPick.Peer): String? {
        val host = peer.host.hostAddress.orEmpty().substringBefore('%')
        val known = saved.any { it.name == peer.name && it.host == host }
        return listOfNotNull(
            activity.getString(R.string.pair_known).takeIf { known },
            host.takeIf { peers.count { it.name == peer.name } > 1 },
        ).joinToString(" · ").ifEmpty { null }
    }
}

/** In the saved state of a screen that turned with its Mac list open. */
internal const val KEY_PICKING = "picking"

@Composable
fun MacPickerDialog(search: MacSearch, onDismiss: () -> Unit) {
    val peers = search.peers
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.pair_choose_title)) },
        text = {
            Column(
                Modifier.heightIn(max = 380.dp).verticalScroll(rememberScrollState()).animateContentSize(MaterialTheme.motionScheme.defaultSpatialSpec()),
                verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.m),
            ) {
                if (peers.isNotEmpty()) GroupCard {
                    for (peer in peers) item {
                        val note = search.note(peer)
                        SegmentRow(
                            leadingContent = { IconBox(R.drawable.ic_laptop) },
                            supportingContent = note?.let { { Text(it) } },
                            modifier = Modifier.semantics { role = Role.Button },
                            onClick = { search.pick(peer); onDismiss() },
                        ) { Text(peer.name) }
                    }
                }
                if (search.searching) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.m)) {
                    CircularProgressIndicator(Modifier.size(AndroMacSize.icon), strokeWidth = 3.dp)
                    Text(stringResource(R.string.pair_searching), color = MaterialTheme.colorScheme.onSurfaceVariant)
                } else if (peers.isEmpty()) Text(stringResource(R.string.onboarding_step1_missing), color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (peers.isNotEmpty()) Text(
                    stringResource(R.string.pair_shared_network),
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        },
        confirmButton = {
            TextButton(onClick = search::search, enabled = !search.searching) { Text(stringResource(R.string.pair_search_again)) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(android.R.string.cancel)) } },
    )
}
