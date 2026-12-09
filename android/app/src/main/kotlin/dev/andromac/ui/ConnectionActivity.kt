package dev.andromac.ui

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Store
import dev.andromac.net.LinkService
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.IconBox
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.ValueRow
import dev.andromac.ui.theme.setAndroMacContent

/**
 * The link to the Mac: its state, the saved Macs to switch between, and the way out. The phone
 * always reconnects on its own; Connect now only asks for an attempt right away. Addresses stay
 * in the diagnostics of the help screen.
 */
class ConnectionActivity : ComponentActivity() {

    private lateinit var store: Store
    private var search by mutableStateOf<MacSearch?>(null)
    private var forgetting by mutableStateOf<Store.SavedMac?>(null)

    private class MacItem(val mac: Store.SavedMac, val name: String, val detail: String, val active: Boolean)

    private class Ui(
        val state: String, val lastSeen: String?,
        val macs: List<MacItem>, val connected: Boolean, val paired: Boolean,
    )

    private var ui by mutableStateOf<Ui?>(null)

    /** A new pairing's code is confirmed on the main screen, so this one steps aside for it. */
    private val listener: (Link.State) -> Unit = { s ->
        runOnUiThread {
            if (s !is Link.State.NeedsPairing) render()
            else startActivity(
                Intent(this, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            )
        }
    }

    @OptIn(ExperimentalFoundationApi::class)
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        render()
        setAndroMacContent {
            val state = ui ?: return@setAndroMacContent
            AndroMacScaffold(stringResource(R.string.connection_title), onBack = ::finish) {
                item { SectionHeader(stringResource(R.string.connection_section_macs)) }
                item {
                    GroupCard {
                        for (item in state.macs) {
                            // The Mac in use says the link's state under its name: one place, no separate Status.
                            val detail = if (item.active) listOfNotNull(state.state, state.lastSeen).joinToString(" · ") else item.detail
                            ListItem(
                                supportingContent = detail.ifEmpty { null }?.let { { Text(it) } },
                                leadingContent = { IconBox(R.drawable.ic_laptop) },
                                trailingContent = if (item.active && state.macs.size > 1) {
                                    { Text(stringResource(R.string.mac_in_use), color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.labelLarge) }
                                } else null,
                                colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                                modifier = Modifier.combinedClickable(
                                    role = Role.Button,
                                    onLongClick = { forgetting = item.mac },
                                    onClick = {
                                        if (item.active) {
                                            if (!state.connected) LinkService.start(this@ConnectionActivity, LinkService.ACTION_CONNECT)
                                        } else {
                                            store.activate(item.mac)
                                            LinkService.start(this@ConnectionActivity, LinkService.ACTION_SWITCH)
                                            render()
                                        }
                                    },
                                ),
                            ) { Text(item.name) }
                        }
                        if (state.paired && !state.connected) {
                            NavRow(stringResource(R.string.connection_now), icon = R.drawable.ic_replay, chevron = false) {
                                LinkService.start(this@ConnectionActivity, LinkService.ACTION_CONNECT)
                            }
                        }
                        NavRow(stringResource(R.string.mac_add), icon = R.drawable.ic_add, chevron = false) {
                            if (search == null) search = MacSearch(this@ConnectionActivity, store).also { it.search() }
                        }
                    }
                }
                if (state.paired) item {
                    GroupCard {
                        NavRow(
                            stringResource(R.string.unpair), chevron = false,
                            titleColor = MaterialTheme.colorScheme.error,
                        ) { store.activeMac?.let { forgetting = it } }
                    }
                }
            }
            search?.let { s -> MacPickerDialog(s, onDismiss = { s.close(); search = null }) }
            forgetting?.let { mac ->
                val active = mac.key == store.activeMac?.key
                AlertDialog(
                    onDismissRequest = { forgetting = null },
                    title = { Text(stringResource(R.string.unpair)) },
                    text = {
                        Text(if (active) stringResource(R.string.unpair_confirm) else stringResource(R.string.mac_forget_confirm, mac.name))
                    },
                    confirmButton = {
                        TextButton(onClick = {
                            forgetting = null
                            store.forget(mac)
                            // The active one: its live link goes too, and the loop parks unpaired.
                            LinkService.start(this@ConnectionActivity, if (active) LinkService.ACTION_SWITCH else null)
                            if (store.savedMacs.isEmpty()) finish() else render()
                        }) { Text(stringResource(R.string.unpair)) }
                    },
                    dismissButton = { TextButton(onClick = { forgetting = null }) { Text(stringResource(android.R.string.cancel)) } },
                )
            }
        }
    }

    override fun onStart() {
        super.onStart()
        Link.addListener(listener)
        render()
    }

    override fun onStop() {
        Link.removeListener(listener)
        search?.close()
        search = null
        super.onStop()
    }

    private fun render() {
        val state = Link.state
        val paired = store.isPaired
        val connected = state is Link.State.Connected
        val none = getString(R.string.diag_none)
        val active = store.activeMac
        val seen = active?.lastSeen?.takeIf { it > 0 && !connected }
        ui = Ui(
            state = getString(
                when {
                    state is Link.State.Connected -> R.string.state_connected
                    state is Link.State.Searching -> R.string.state_waiting_mac
                    !paired -> R.string.state_unpaired
                    else -> R.string.state_offline
                }
            ),
            lastSeen = seen?.let { ago(it).toString() },
            // One row per saved Mac: name and last seen, the active one marked.
            macs = store.savedMacs.map { mac ->
                val isActive = mac.key == active?.key
                val lastSeen = if (isActive && connected || mac.lastSeen <= 0) null
                    else getString(R.string.mac_last_seen, ago(mac.lastSeen))
                MacItem(mac, mac.name.ifEmpty { none }, lastSeen.orEmpty(), isActive)
            },
            connected = connected, paired = paired,
        )
    }
}
