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
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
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
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Store
import dev.andromac.feature.ClipHistory
import dev.andromac.feature.ClipboardBridge
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.EmptyState
import dev.andromac.ui.settings.ClipboardSettingsActivity
import dev.andromac.ui.settings.ago
import dev.andromac.ui.theme.AndroMacSpacing

/**
 * The recent clipboard entries in both directions, from the in-memory [ClipHistory].
 * Tap copies an entry back to this phone, a long press sends it to the Mac and a swipe clears it.
 * A cut text opens in place, and a link opens in the browser.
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
            spacing = AndroMacSpacing.s,
            state = list,
        ) {
            if (history.isEmpty()) {
                item { EmptyState(R.drawable.ic_clipboard, stringResource(R.string.history_empty), stringResource(R.string.history_empty_hint)) }
            } else {
                itemsIndexed(history, key = { _, row -> row.id }, contentType = { _, _ -> "clip" }) { index, entry ->
                    val swipe = rememberSwipeToDismissBoxState()
                    // The Mac's swipe: one entry goes, without asking, as a notification does.
                    SwipeToDismissBox(
                        swipe,
                        backgroundContent = {
                            val fromStart = swipe.dismissDirection == SwipeToDismissBoxValue.StartToEnd
                            if (swipe.dismissDirection != SwipeToDismissBoxValue.Settled) Box(
                                Modifier.fillMaxSize().clip(MaterialTheme.shapes.large).background(MaterialTheme.colorScheme.errorContainer).padding(horizontal = AndroMacSpacing.xl),
                                contentAlignment = if (fromStart) Alignment.CenterStart else Alignment.CenterEnd,
                            ) { Icon(painterResource(R.drawable.ic_delete), null, tint = MaterialTheme.colorScheme.onErrorContainer) }
                        },
                        modifier = Modifier.animateItem(),
                        onDismiss = { ClipHistory.remove(entry.id) },
                    ) { Clip(entry, newest = index == 0) }
                }
            }
        }
    }

    /** The text over the card's whole width, and under it where it came from and what can be done with it. */
    @Composable
    private fun Clip(entry: ClipHistory.Entry, newest: Boolean) {
        val colors = MaterialTheme.colorScheme
        val container by animateColorAsState(if (newest) colors.secondaryContainer else colors.surfaceContainer, MaterialTheme.motionScheme.defaultEffectsSpec(), label = "clip")
        val quiet = if (newest) colors.onSecondaryContainer else colors.onSurfaceVariant
        val clear = stringResource(R.string.history_clear)
        var open by rememberSaveable { mutableStateOf(false) }
        var cut by remember { mutableStateOf(false) }
        val link = remember(entry.id) { webLink(entry.text) }
        // An address alone: where it leads first, the rest of it below.
        val site = remember(link) { link?.takeIf { it == entry.text.trim() }?.let { Uri.parse(it).host?.removePrefix("www.") } }
        Column(
            Modifier.fillMaxWidth().clip(MaterialTheme.shapes.large).background(container)
                .combinedClickable(
                    role = Role.Button, onClickLabel = stringResource(R.string.history_copy),
                    onLongClickLabel = stringResource(R.string.history_send), onLongClick = { send(entry.text) }, onClick = { bridge.copyHere(entry.text) },
                )
                .semantics { customActions = listOf(CustomAccessibilityAction(clear) { ClipHistory.remove(entry.id); true }) }
                .padding(start = AndroMacSpacing.l, top = AndroMacSpacing.l, end = AndroMacSpacing.s, bottom = AndroMacSpacing.xs)
                .animateContentSize(MaterialTheme.motionScheme.defaultSpatialSpec()),
        ) {
            if (site != null) Text(site, Modifier.padding(end = AndroMacSpacing.s), style = MaterialTheme.typography.titleMedium, color = colors.onSurface, maxLines = 1, overflow = TextOverflow.Ellipsis)
            val room = if (open) OPENED else SHOWN
            Text(
                if (entry.text.length > room) entry.text.take(room) + "…" else entry.text,
                Modifier.padding(end = AndroMacSpacing.s),
                style = if (site == null) MaterialTheme.typography.bodyLarge else MaterialTheme.typography.bodyMedium,
                color = if (site == null) colors.onSurface else quiet,
                maxLines = if (open) Int.MAX_VALUE else if (site == null) 4 else 2, overflow = TextOverflow.Ellipsis,
                onTextLayout = { if (!open) cut = it.hasVisualOverflow },
            )
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Icon(painterResource(if (entry.fromMac) R.drawable.ic_laptop else R.drawable.ic_phone), null, Modifier.size(16.dp), tint = quiet)
                Text(
                    getString(if (entry.fromMac) R.string.history_from_mac else R.string.history_to_mac, ago(entry.time, opened)),
                    Modifier.weight(1f).padding(horizontal = AndroMacSpacing.s), style = MaterialTheme.typography.bodyMedium, color = quiet,
                )
                if (cut || open) {
                    val turn by animateFloatAsState(if (open) -90f else 90f, MaterialTheme.motionScheme.defaultSpatialSpec(), label = "turn")
                    Action(R.drawable.ic_chevron, if (open) R.string.update_notes_less else R.string.recent_all, quiet, Modifier.rotate(turn)) { open = !open }
                }
                if (link != null) Action(R.drawable.ic_open, R.string.history_open_link, quiet) { browse(link) }
                Action(R.drawable.ic_copy, R.string.history_copy, quiet) { bridge.copyHere(entry.text) }
                Action(R.drawable.ic_send, R.string.history_send, quiet) { send(entry.text) }
            }
        }
    }

    @Composable
    private fun Action(icon: Int, label: Int, tint: Color, modifier: Modifier = Modifier, onClick: () -> Unit) =
        IconButton(onClick) { Icon(painterResource(icon), stringResource(label), modifier.size(20.dp), tint) }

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

/** More than four lines hold on any screen; a whole 64 KB clip was measured to show them. */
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
