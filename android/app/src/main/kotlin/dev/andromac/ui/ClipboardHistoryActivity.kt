// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberSwipeToDismissBoxState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Store
import dev.andromac.feature.ClipHistory
import dev.andromac.feature.ClipboardBridge
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.Segment
import dev.andromac.ui.components.SegmentRow
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.setAndroMacContent

/**
 * The recent clipboard entries in both directions, from the in-memory [ClipHistory].
 * Tap copies an entry back to this phone; the send button (or a long press) sends it to the Mac, and
 * a swipe clears it.
 * Refreshes only when an entry arrives or leaves: no timer, the relative times are as of opening.
 */
class ClipboardHistoryActivity : ComponentActivity() {

    private lateinit var bridge: ClipboardBridge
    private var entries by mutableStateOf<List<ClipHistory.Entry>>(emptyList())
    private var opened = System.currentTimeMillis()
    private val changed: () -> Unit = { runOnUiThread { load() } }

    @OptIn(ExperimentalFoundationApi::class)
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        bridge = ClipboardBridge(this, Store(this))
        setAndroMacContent {
            val history = entries
            var confirmClear by remember { mutableStateOf(false) }
            if (confirmClear) AlertDialog(
                onDismissRequest = { confirmClear = false },
                title = { Text(stringResource(R.string.history_clear_confirm)) },
                confirmButton = {
                    TextButton(onClick = { confirmClear = false; ClipHistory.clear() }) {
                        Text(stringResource(R.string.history_clear))
                    }
                },
                dismissButton = {
                    TextButton(onClick = { confirmClear = false }) { Text(stringResource(android.R.string.cancel)) }
                },
            )
            AndroMacScaffold(
                stringResource(R.string.history_title), onBack = ::finish,
                actions = {
                    if (history.isNotEmpty()) IconButton(onClick = { confirmClear = true }) {
                        Icon(painterResource(R.drawable.ic_delete), stringResource(R.string.history_clear))
                    }
                },
                spacing = ListItemDefaults.SegmentedGap,
            ) {
                if (history.isEmpty()) {
                    item { NoteText(stringResource(R.string.history_empty)) }
                } else {
                    itemsIndexed(history, key = { _, row -> row.id }, contentType = { _, _ -> "clip" }) { index, entry ->
                        val meta = getString(if (entry.fromMac) R.string.history_from_mac else R.string.history_to_mac, ago(entry.time, opened))
                        val shapes = ListItemDefaults.segmentedShapes(index, history.size)
                        val clear = stringResource(R.string.history_clear)
                        val swipe = rememberSwipeToDismissBoxState()
                        // The Mac's swipe: one entry goes, without asking, as a notification does.
                        SwipeToDismissBox(
                            swipe,
                            backgroundContent = {
                                val fromStart = swipe.dismissDirection == SwipeToDismissBoxValue.StartToEnd
                                if (swipe.dismissDirection != SwipeToDismissBoxValue.Settled) Box(
                                    Modifier.fillMaxSize().clip(shapes.shape).background(MaterialTheme.colorScheme.errorContainer).padding(horizontal = AndroMacSpacing.xl),
                                    contentAlignment = if (fromStart) Alignment.CenterStart else Alignment.CenterEnd,
                                ) { Icon(painterResource(R.drawable.ic_delete), null, tint = MaterialTheme.colorScheme.onErrorContainer) }
                            },
                            modifier = Modifier.animateItem(),
                            onDismiss = { ClipHistory.remove(entry.id) },
                        ) {
                            SegmentRow(
                                segment = Segment(shapes, MaterialTheme.colorScheme.surfaceContainer),
                                supportingContent = { Text(meta) },
                                leadingContent = {
                                    Icon(
                                        painterResource(if (entry.fromMac) R.drawable.ic_arrow_down else R.drawable.ic_arrow_up), null,
                                        tint = MaterialTheme.colorScheme.primary,
                                    )
                                },
                                trailingContent = {
                                    IconButton(onClick = { send(entry.text) }) {
                                        Icon(painterResource(R.drawable.ic_send), stringResource(R.string.history_send))
                                    }
                                },
                                modifier = Modifier.semantics {
                                    customActions = listOf(CustomAccessibilityAction(clear) { ClipHistory.remove(entry.id); true })
                                },
                                interaction = Modifier.combinedClickable(role = Role.Button, onLongClickLabel = stringResource(R.string.history_send), onLongClick = { send(entry.text) }, onClick = { copy(entry.text) }),
                            ) { Text(entry.text, maxLines = 3, overflow = TextOverflow.Ellipsis) }
                        }
                    }
                }
            }
        }
    }

    override fun onStart() {
        super.onStart()
        ClipHistory.addListener(changed)
        opened = System.currentTimeMillis()
        load()
    }

    override fun onStop() {
        ClipHistory.removeListener(changed)
        super.onStop()
    }

    private fun load() {
        entries = ClipHistory.list()
    }

    private fun copy(text: String) {
        // Marked as the Mac's, so returning to the app does not send it straight back.
        ClipboardBridge.lastFromMac = text
        getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("AndroMac", text))
        // Android 13+ confirms a copy itself; a toast on top would say it twice.
        if (Build.VERSION.SDK_INT < 33) Toast.makeText(this, R.string.clip_pasted, Toast.LENGTH_SHORT).show()
    }

    private fun send(text: String) {
        val sent = Link.isConnected && bridge.sendText(text)
        Toast.makeText(this, if (sent) R.string.clip_sent else R.string.clip_offline, Toast.LENGTH_SHORT).show()
    }
}
