package dev.andromac.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Store
import dev.andromac.feature.ClipHistory
import dev.andromac.feature.ClipboardBridge
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.theme.setAndroMacContent

/**
 * The recent clipboard entries in both directions, from the in-memory [ClipHistory].
 * Tap copies an entry back to this phone; the send button (or a long press) sends it to the Mac.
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
            AndroMacScaffold(
                stringResource(R.string.history_title), onBack = ::finish,
                actions = {
                    if (entries.isNotEmpty()) IconButton(onClick = { ClipHistory.clear() }) {
                        Icon(painterResource(R.drawable.ic_delete), stringResource(R.string.history_clear))
                    }
                },
            ) {
                if (entries.isEmpty()) {
                    item {
                        Box(Modifier.fillMaxWidth().padding(32.dp), contentAlignment = Alignment.Center) {
                            Text(stringResource(R.string.history_empty), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                } else {
                    item {
                        GroupCard {
                            for (entry in entries) {
                                val meta = getString(if (entry.fromMac) R.string.history_from_mac else R.string.history_to_mac, ago(entry.time, opened))
                                ListItem(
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
                                    colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                                    modifier = Modifier.combinedClickable(role = Role.Button, onLongClick = { send(entry.text) }, onClick = { copy(entry.text) }),
                                ) { Text(entry.text, maxLines = 3, overflow = TextOverflow.Ellipsis) }
                            }
                        }
                    }
                    item { NoteText(stringResource(R.string.history_note)) }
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

    private fun load() { entries = ClipHistory.list() }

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
