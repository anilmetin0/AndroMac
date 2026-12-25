// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.setup

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.animation.animateContentSize
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Store
import dev.andromac.net.LinkService
import dev.andromac.ui.HomeActivity
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.IconBox
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SegmentRow
import dev.andromac.ui.settings.ago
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
        val macs: List<MacItem>, val connected: Boolean, val paired: Boolean, val keyChanged: Boolean, val pairing: Boolean,
    )

    private var ui by mutableStateOf<Ui?>(null)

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
        setAndroMacContent {
            val state = ui ?: return@setAndroMacContent
            AndroMacScaffold(stringResource(R.string.connection_title), onBack = ::finish) {
                item { SectionHeader(stringResource(R.string.connection_section_macs)) }
                item {
                    GroupCard(Modifier.animateContentSize(MaterialTheme.motionScheme.defaultSpatialSpec())) {
                        // The Mac just picked, until it shows its code or does not answer.
                        if (state.pairing) item {
                            SegmentRow(leadingContent = { IconBox(R.drawable.ic_laptop) }) { Text(stringResource(R.string.state_connecting)) }
                        }
                        for (row in state.macs) item {
                            // The Mac in use says the link's state under its name: one place, no separate Status.
                            val detail = if (row.active) listOfNotNull(state.state, state.lastSeen, row.detail.ifEmpty { null }).joinToString(" · ") else row.detail
                            // The Mac on the line has nothing to tap for.
                            val idle = row.active && state.connected
                            SegmentRow(
                                supportingContent = detail.ifEmpty { null }?.let { { Text(it) } },
                                leadingContent = { IconBox(R.drawable.ic_laptop) },
                                trailingContent = if (row.active && state.macs.size > 1) {
                                    { Text(stringResource(R.string.mac_in_use), color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.labelLarge) }
                                } else null,
                                modifier = if (idle) Modifier else Modifier.semantics { role = Role.Button },
                                onClick = if (idle) null else {
                                    {
                                        if (row.active) connectNow() else {
                                            store.activate(row.mac)
                                            LinkService.start(this@ConnectionActivity, LinkService.ACTION_SWITCH)
                                            render()
                                        }
                                    }
                                },
                            ) { Text(row.name) }
                        }
                        if (state.paired && !state.connected) item {
                            NavRow(
                                stringResource(if (state.keyChanged) R.string.key_changed_review else R.string.connection_now),
                                icon = R.drawable.ic_replay, chevron = false, onClick = ::connectNow,
                            )
                        }
                        if (state.connected) item {
                            NavRow(stringResource(R.string.disconnect), icon = R.drawable.ic_close, chevron = false) {
                                LinkService.start(this@ConnectionActivity, LinkService.ACTION_DISCONNECT)
                            }
                        }
                        item {
                            NavRow(stringResource(R.string.mac_add), icon = R.drawable.ic_add, chevron = false, onClick = ::openPicker)
                        }
                    }
                }
                if (state.macs.size > 1) item { NoteText(stringResource(R.string.macs_switches_note)) }
                if (state.macs.isNotEmpty()) item {
                    GroupCard {
                        for (row in state.macs) item {
                            NavRow(
                                stringResource(R.string.unpair), chevron = false,
                                subtitle = if (state.macs.size > 1) listOf(row.name, row.detail).filter { it.isNotEmpty() }.joinToString(" · ") else null,
                                titleColor = MaterialTheme.colorScheme.error,
                            ) { forgetting = row.mac }
                        }
                    }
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
            startActivity(Intent(this, HomeActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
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
                    state is Link.State.Searching -> R.string.state_waiting_mac
                    state is Link.State.KeyChanged -> R.string.state_key_changed
                    !paired -> R.string.state_unpaired
                    Link.restLeft > 0 -> R.string.state_disconnected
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
            connected = connected, paired = paired, keyChanged = state is Link.State.KeyChanged,
            pairing = state is Link.State.Searching && !paired,
        )
    }
}
