// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.setup

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.SharedSetting
import dev.andromac.core.Store
import dev.andromac.feature.SettingsSync
import dev.andromac.net.LinkService
import dev.andromac.ui.HomeActivity
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.CardButton
import dev.andromac.ui.components.CardState
import dev.andromac.ui.components.ConnectionCard
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.MacPicture
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SegmentRow
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.onSharedChange
import dev.andromac.ui.settings.ago
import dev.andromac.ui.stateColor
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing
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

    private data class MacItem(val mac: Store.SavedMac, val name: String, val detail: String, val active: Boolean)

    private data class Ui(
        val state: String, val lastSeen: String?,
        val macs: List<MacItem>, val connected: Boolean, val keyChanged: Boolean, val pairing: Boolean,
        /** On its way to the Mac right now, not waiting for it. */
        val busy: Boolean, val dot: Color,
    )

    private var ui by mutableStateOf<Ui?>(null)
    private var auto by mutableStateOf(true)

    /** A new pairing's code is confirmed on the main screen, so this one steps aside for it. */
    private val listener: (Link.State) -> Unit = { s ->
        runOnUiThread {
            render()
            if (s is Link.State.NeedsPairing) startActivity(
                Intent(this, HomeActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            )
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        onSharedChange(store) { render() }
        setAndroMacContent {
            val state = ui ?: return@setAndroMacContent
            val active = state.macs.firstOrNull { it.active }
            val others = state.macs.filterNot { it.active }
            AndroMacScaffold(stringResource(R.string.connection_title), onBack = ::finish) {
                // While a new Mac is dialled it has no name here yet.
                if (active != null || state.pairing) item(key = "mac") {
                    ConnectionCard(
                        CardState(
                            active?.name ?: stringResource(R.string.tab_mac), if (state.pairing) stringResource(R.string.state_connecting) else state.state, state.dot,
                            detail = listOfNotNull(state.lastSeen, active?.detail?.ifEmpty { null }).joinToString(" · ").ifEmpty { null },
                            primaryLabel = when {
                                active == null || state.connected || state.busy -> null
                                state.keyChanged -> stringResource(R.string.key_changed_review)
                                else -> stringResource(R.string.connection_now)
                            },
                            connected = state.connected, busy = state.busy, shape = active?.mac?.shape ?: Protocol.MacShape.NOTCH,
                        ),
                        onPrimary = ::connectNow,
                        buttons = listOfNotNull(
                            CardButton(stringResource(R.string.disconnect), R.drawable.ic_disconnect) {
                                LinkService.start(this@ConnectionActivity, LinkService.ACTION_DISCONNECT)
                            }.takeIf { state.connected },
                        ),
                    )
                }
                if (active != null) item(key = "auto") {
                    GroupCard {
                        item {
                            SwitchRow(stringResource(R.string.auto_connect), auto, {
                                SettingsSync.set(store, SharedSetting.AUTO_CONNECT, it)
                                auto = store.autoConnect
                                if (it) LinkService.start(this@ConnectionActivity, LinkService.ACTION_RESUME)
                            }, subtitle = stringResource(if (auto) R.string.auto_connect_on else R.string.auto_connect_off))
                        }
                    }
                }
                if (others.isNotEmpty()) item { SectionHeader(stringResource(if (active == null) R.string.connection_section_macs else R.string.connection_section_others)) }
                item {
                    GroupCard(Modifier.animateContentSize(MaterialTheme.motionScheme.defaultSpatialSpec())) {
                        for (row in others) item {
                            SegmentRow(
                                supportingContent = row.detail.ifEmpty { null }?.let { { Text(it) } },
                                leadingContent = { MacPicture(row.mac.shape) },
                                trailingContent = {
                                    IconButton(onClick = { forgetting = row.mac }) {
                                        Icon(painterResource(R.drawable.ic_delete), stringResource(R.string.mac_forget_named, row.name), tint = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                },
                                modifier = Modifier.semantics { role = Role.Button },
                                onClick = {
                                    store.activate(row.mac)
                                    LinkService.start(this@ConnectionActivity, LinkService.ACTION_SWITCH)
                                    render()
                                },
                            ) { Text(row.name) }
                        }
                        item {
                            NavRow(stringResource(if (state.macs.isEmpty()) R.string.mac_add_first else R.string.mac_add), icon = R.drawable.ic_add, chevron = false, onClick = ::openPicker)
                        }
                    }
                }
                if (state.macs.size > 1) item { NoteText(stringResource(R.string.macs_switches_note)) }
                if (active != null) item(key = "forget") {
                    Button(
                        onClick = { forgetting = active.mac }, shapes = ButtonDefaults.shapes(),
                        colors = ButtonDefaults.buttonColors(MaterialTheme.colorScheme.surfaceContainerLow, MaterialTheme.colorScheme.error),
                        modifier = Modifier.fillMaxWidth().padding(top = AndroMacSpacing.l).heightIn(min = AndroMacSize.bottomAction),
                    ) { Text(stringResource(R.string.unpair)) }
                }
            }
            search?.let { s -> MacPickerDialog(s, onDismiss = { s.close(); search = null }) }
            forgetting?.let { mac ->
                val active = mac.key == store.activeMacKey
                AlertDialog(
                    onDismissRequest = { forgetting = null },
                    title = { Text(stringResource(R.string.unpair)) },
                    text = {
                        Text(if (store.savedMacs.size == 1) stringResource(R.string.unpair_confirm) else stringResource(R.string.mac_forget_confirm, mac.name))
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
        if (savedInstanceState?.getBoolean(KEY_PICKING) == true) openPicker()
    }

    override fun onStart() {
        super.onStart()
        Link.addListener(listener) // Delivers the current state immediately, including on first start.
    }

    /** Local network access was asked for on the way to the Mac picker, which opens once it is granted. */
    private var pickAfterGrant = false

    private fun openPicker() {
        if (needsLocalNetwork()) { pickAfterGrant = true; return }
        if (search == null) search = MacSearch(this).also { it.search() }
    }

    private fun connectNow() {
        // Connecting again changes nothing while the key is another one; the home screen asks about it.
        if (Link.state is Link.State.KeyChanged) {
            startActivity(Intent(this, HomeActivity::class.java).putExtra(HomeActivity.EXTRA_REVIEW, true)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
            return
        }
        if (!needsLocalNetwork()) LinkService.start(this, LinkService.ACTION_CONNECT)
    }

    @Deprecated("Deprecated in Java")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        @Suppress("DEPRECATION")
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        onPermissionsResult(permissions, grantResults)
        if (pickAfterGrant) {
            pickAfterGrant = false
            if (Permission.LOCAL_NETWORK.granted(this)) openPicker()
        }
    }

    override fun onStop() {
        Link.removeListener(listener)
        reopenPicker = search != null && isChangingConfigurations
        search?.close()
        search = null
        super.onStop()
    }

    /** As on the main screen: the list comes back after the phone turned. */
    private var reopenPicker = false

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(KEY_PICKING, reopenPicker)
    }

    private fun render() {
        auto = store.autoConnect
        val state = Link.state
        val paired = store.isPaired
        val connected = state is Link.State.Connected
        val none = getString(R.string.diag_none)
        val macs = store.savedMacs
        val activeKey = store.activeMacKey
        val active = macs.firstOrNull { it.key == activeKey }
        val seen = active?.lastSeen?.takeIf { it > 0 && !connected }
        ui = Ui(
            state = getString(
                when {
                    state is Link.State.Connected -> R.string.state_connected
                    state is Link.State.Searching -> if (Link.waiting) R.string.state_waiting_mac else R.string.state_connecting
                    state is Link.State.KeyChanged -> R.string.state_key_changed
                    !paired -> R.string.state_unpaired
                    Link.resting -> R.string.state_disconnected
                    else -> R.string.state_offline
                }
            ),
            lastSeen = seen?.let { ago(it).toString() },
            // One row per saved Mac: name and last seen, the active one marked.
            macs = macs.map { mac ->
                val isActive = mac.key == activeKey
                val lastSeen = if (isActive || mac.lastSeen <= 0) null
                    else getString(R.string.mac_last_seen, ago(mac.lastSeen))
                // Two of the same name: the address tells them apart, as in the picker.
                val host = mac.host.takeIf { macs.count { it.name == mac.name } > 1 && it.isNotEmpty() }
                MacItem(mac, mac.name.ifEmpty { none }, listOfNotNull(host, lastSeen).joinToString(" · "), isActive)
            },
            connected = connected, keyChanged = state is Link.State.KeyChanged,
            pairing = state is Link.State.Searching && !paired,
            busy = state is Link.State.Searching && !Link.waiting, dot = stateColor(state),
        )
    }
}
