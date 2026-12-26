// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.main

import android.content.Intent
import android.net.Uri
import android.text.SpannableString
import android.text.style.URLSpan
import android.text.util.Linkify
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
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
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Store
import dev.andromac.feature.ClipHistory
import dev.andromac.feature.ClipboardBridge
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.EmptyState
import dev.andromac.ui.components.Segment
import dev.andromac.ui.components.SegmentRow
import dev.andromac.ui.settings.ClipboardSettingsActivity
import dev.andromac.ui.settings.ago
import dev.andromac.ui.theme.AndroMacSpacing

/**
 * The recent clipboard entries in both directions, from the in-memory [ClipHistory].
 * Tap copies an entry back to this phone; the send button (or a long press) sends it to the Mac, and
 * a swipe clears it. A cut text opens in place, and a link opens in the browser.
 * Refreshes only when an entry arrives or leaves: no timer, the relative times are as of then.
 */
internal class ClipboardPage(activity: ComponentActivity) : Page(activity) {

    private val bridge = ClipboardBridge(activity, Store(activity))
    private var entries by mutableStateOf<List<ClipHistory.Entry>>(emptyList())
    private var opened by mutableLongStateOf(System.currentTimeMillis())
    private val changed: () -> Unit = { activity.runOnUiThread { load() } }

    @OptIn(ExperimentalFoundationApi::class)
    @Composable
    override fun Content() {
        val history = entries
        // A list keeps its first row in place, so a copy that arrives would land above the screen's edge.
        val list = rememberLazyListState()
        SideEffect { if (!list.canScrollBackward) list.requestScrollToItem(0) }
        var confirmClear by rememberSaveable { mutableStateOf(false) }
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
            stringResource(R.string.history_title), onBack = null,
            actions = {
                if (history.isNotEmpty()) IconButton(onClick = { confirmClear = true }) {
                    Icon(painterResource(R.drawable.ic_delete), stringResource(R.string.history_clear))
                }
                IconButton(onClick = { startActivity(Intent(activity, ClipboardSettingsActivity::class.java)) }) {
                    Icon(painterResource(R.drawable.ic_tune), stringResource(R.string.history_settings))
                }
            },
            spacing = ListItemDefaults.SegmentedGap,
            state = list,
        ) {
            if (history.isEmpty()) {
                item { EmptyState(R.drawable.ic_clipboard, stringResource(R.string.history_empty), stringResource(R.string.history_empty_hint)) }
            } else {
                itemsIndexed(history, key = { _, row -> row.id }, contentType = { _, _ -> "clip" }) { index, entry ->
                    val meta = getString(if (entry.fromMac) R.string.history_from_mac else R.string.history_to_mac, ago(entry.time, opened))
                    val shapes = ListItemDefaults.segmentedShapes(index, history.size)
                    val clear = stringResource(R.string.history_clear)
                    val copy = stringResource(R.string.history_copy)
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
                        var open by rememberSaveable { mutableStateOf(false) }
                        var cut by remember { mutableStateOf(false) }
                        val link = remember(entry.id) { webLink(entry.text) }
                        SegmentRow(
                            segment = Segment(shapes, MaterialTheme.colorScheme.surfaceContainer),
                            supportingContent = {
                                FlowRow(itemVerticalAlignment = Alignment.CenterVertically) {
                                    Text(meta)
                                    if (link != null) RowAction(R.string.history_open_link) { browse(link) }
                                    if (cut || open) RowAction(if (open) R.string.update_notes_less else R.string.recent_all) { open = !open }
                                }
                            },
                            verticalAlignment = if (open) Alignment.Top else Alignment.CenterVertically,
                            trailingContent = {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    // Not a button of its own: the whole row is what copies.
                                    Icon(painterResource(R.drawable.ic_copy), null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                                    IconButton(onClick = { send(entry.text) }) {
                                        Icon(painterResource(R.drawable.ic_send), stringResource(R.string.history_send))
                                    }
                                }
                            },
                            modifier = Modifier.semantics {
                                role = Role.Button
                                onClick(copy, null)
                                customActions = listOf(CustomAccessibilityAction(clear) { ClipHistory.remove(entry.id); true })
                            },
                            onLongClickLabel = stringResource(R.string.history_send), onLongClick = { send(entry.text) }, onClick = { bridge.copyHere(entry.text) },
                        ) {
                            val room = if (open) OPENED else SHOWN
                            Text(
                                if (entry.text.length > room) entry.text.take(room) + "…" else entry.text,
                                Modifier.animateContentSize(MaterialTheme.motionScheme.defaultSpatialSpec()),
                                maxLines = if (open) Int.MAX_VALUE else 3, overflow = TextOverflow.Ellipsis,
                                onTextLayout = { if (!open) cut = it.hasVisualOverflow },
                            )
                        }
                    }
                }
            }
        }
    }

    override fun onShow() {
        ClipHistory.addListener(changed)
        load()
    }

    override fun onHide() = ClipHistory.removeListener(changed)

    private fun load() {
        opened = System.currentTimeMillis()
        entries = ClipHistory.list()
    }

    private fun browse(link: String) {
        val _ = runCatching { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link).normalizeScheme())) }
    }

    private fun send(text: String) {
        Toast.makeText(this, bridge.sendText(text), Toast.LENGTH_SHORT).show()
    }
}

/** More than three lines hold on any screen; a whole 64 KB clip was measured to show them. */
private const val SHOWN = 1000

/** What an opened entry shows; copying and sending always take all of it. */
private const val OPENED = 10_000

/**
 * The first web address in [text], as the Mac finds one. Only http and https: a text from the Mac never
 * opens anything but the browser. One that runs on past the part searched is not the whole address.
 */
private fun webLink(text: String): String? {
    val part = SpannableString(text.take(OPENED))
    Linkify.addLinks(part, Linkify.WEB_URLS)
    return part.getSpans(0, part.length, URLSpan::class.java)
        .filter { it.url.startsWith("http", ignoreCase = true) && part.getSpanEnd(it) < OPENED }
        .minByOrNull(part::getSpanStart)?.url
}

/** A quiet action beside an entry's time. */
@Composable
private fun RowAction(label: Int, onClick: () -> Unit) {
    TextButton(onClick) { Text(stringResource(label)) }
}
