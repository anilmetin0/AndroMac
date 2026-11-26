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
import dev.andromac.core.Protocol
import dev.andromac.core.Store
import dev.andromac.net.LinkService
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.components.ValueRow
import dev.andromac.ui.theme.setAndroMacContent

/**
 * The link to the Mac: its state, the saved Macs to switch between, whether the phone
 * reconnects on its own, and the way out.
 *
 * Reconnecting is the service's job and needs no switch to work; the switch exists for the
 * person who wants the phone to stay off the Mac for a while without forgetting it.
 */
class ConnectionActivity : ComponentActivity() {

    private lateinit var store: Store
    private var search by mutableStateOf<MacSearch?>(null)
    private var forgetting by mutableStateOf<Store.SavedMac?>(null)

    private class MacItem(val mac: Store.SavedMac, val name: String, val detail: String, val active: Boolean)

    private class Ui(
        val state: String, val mac: String, val address: String, val lastSeen: String?,
        val macs: List<MacItem>, val auto: Boolean, val connected: Boolean, val paired: Boolean,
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
                item { SectionHeader(stringResource(R.string.connection_section_status)) }
                item {
                    GroupCard {
                        ValueRow(stringResource(R.string.connection_state), state.state)
                        ValueRow(stringResource(R.string.connection_mac), state.mac)
                        ValueRow(stringResource(R.string.connection_address), state.address)
                        state.lastSeen?.let { ValueRow(stringResource(R.string.connection_last_seen), it) }
                    }
                }
                item { SectionHeader(stringResource(R.string.connection_section_macs)) }
                item {
                    GroupCard {
                        for (item in state.macs) {
                            ListItem(
                                supportingContent = item.detail.ifEmpty { null }?.let { { Text(it) } },
                                trailingContent = if (item.active) {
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
                        NavRow(stringResource(R.string.mac_add), icon = R.drawable.ic_laptop, chevron = false) {
                            if (search == null) search = MacSearch(this@ConnectionActivity, store).also { it.search() }
                        }
                    }
                }
                item { SectionHeader(stringResource(R.string.connection_section_options)) }
                item {
                    GroupCard {
                        SwitchRow(
                            stringResource(R.string.connection_auto), state.auto, {
                                // render() moving the switch to a value set elsewhere is no change made here; stamped
                                // now, an old value would become the newest on both sides.
                                if (it != store.autoConnect) {
                                    store.autoConnect = it
                                    Link.send(Protocol.autoConnect(it, store.autoConnectChanged))  // the Mac's switch follows
                                    LinkService.start(this@ConnectionActivity)          // wakes the loop so the new value applies now
                                }
                                render()
                            },
                            subtitle = stringResource(R.string.connection_auto_note),
                        )
                        // Connected, the row is the way off: the same Disconnect as the notification and the tile.
                        // It acts on the state its label was drawn from, so a tap does what the row says.
                        NavRow(
                            stringResource(if (state.connected) R.string.link_disconnect else R.string.connection_now),
                            chevron = false, enabled = state.paired,
                        ) {
                            LinkService.start(this@ConnectionActivity, if (state.connected) LinkService.ACTION_DISCONNECT else LinkService.ACTION_CONNECT)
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
                    !store.autoConnect -> R.string.state_auto_off
                    else -> R.string.state_offline
                }
            ),
            mac = store.pairedName.ifEmpty { none },
            address = store.lastEndpoint?.substringBeforeLast(':') ?: active?.host?.ifEmpty { null } ?: none,
            lastSeen = seen?.let { ago(it).toString() },
            // One row per saved Mac: name, address and last seen, the active one marked.
            macs = store.savedMacs.map { mac ->
                val isActive = mac.key == active?.key
                val lastSeen = if (isActive && connected || mac.lastSeen <= 0) null
                    else getString(R.string.mac_last_seen, ago(mac.lastSeen))
                MacItem(mac, mac.name.ifEmpty { none }, listOfNotNull(mac.host.ifEmpty { null }, lastSeen).joinToString(" · "), isActive)
            },
            auto = store.autoConnect, connected = connected, paired = paired,
        )
    }
}
