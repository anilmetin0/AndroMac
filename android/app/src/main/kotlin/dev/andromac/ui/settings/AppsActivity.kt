// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.os.Bundle
import android.util.LruCache
import androidx.activity.ComponentActivity
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.lifecycleScope
import dev.andromac.R
import dev.andromac.core.Protocol
import dev.andromac.core.Store
import dev.andromac.feature.AppModeSync
import dev.andromac.feature.NotificationRelay
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.ChoiceDialog
import dev.andromac.ui.components.EmptyState
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.Segment
import dev.andromac.ui.components.SegmentRow
import dev.andromac.ui.onSharedChange
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.setAndroMacContent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * The apps that have posted a notification, each with its three tiers.
 *
 * The tier is enforced on the phone: a notification from an OFF app is never sent, and the
 * content of a TITLE-ONLY app never leaves the phone (PROTOCOL §6.6).
 */
class AppsActivity : ComponentActivity() {

    private companion object {
        const val INITIAL_ICONS = 32
        const val ICON_BATCH = 8
        const val LATEST = 4
    }

    private lateinit var store: Store

    private var rows by mutableStateOf<List<Protocol.AppLabel>>(emptyList())
    /** Heard from last: these are the ones being looked for. */
    private var latest by mutableStateOf<List<Protocol.AppLabel>>(emptyList())
    /** Bumped when a tier changes, so the list reads the stored tiers again. */
    private var modes by mutableIntStateOf(0)
    private val iconLoader = Dispatchers.IO.limitedParallelism(1)
    private var icons by mutableStateOf<LruCache<String, ImageBitmap>?>(null)
    private var picking by mutableStateOf<Protocol.AppLabel?>(null)
    private var forgetting by mutableStateOf(false)

    /** By tier, as the store counts them; the dialog offers the most first. */
    private val modeLabels = listOf(R.string.mode_off, R.string.mode_title_only, R.string.mode_full)
    private val modeDetails = listOf(R.string.mode_off_detail, R.string.mode_title_only_detail, R.string.mode_full_detail)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        onSharedChange(store) { modes++ }
        lifecycleScope.launch {
            val (apps, posting) = withContext(Dispatchers.Default) {
                val all = store.appsByLabel
                all to NotificationRelay.heardLast().mapNotNull { pkg -> all.find { it.pkg == pkg } }.take(LATEST)
            }
            latest = posting
            load(apps)
        }
        setAndroMacContent {
            val apps = rows
            val cache = icons ?: return@setAndroMacContent
            var menu by remember { mutableStateOf(false) }
            AndroMacScaffold(
                stringResource(R.string.apps_title), onBack = ::finish,
                actions = {
                    Box {
                        IconButton(onClick = { menu = true }) { Icon(painterResource(R.drawable.ic_more), stringResource(R.string.more)) }
                        DropdownMenu(menu, onDismissRequest = { menu = false }) {
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.apps_forget)) },
                                onClick = { menu = false; forgetting = true },
                            )
                        }
                    }
                },
                spacing = ListItemDefaults.SegmentedGap,
            ) {
                if (apps.isEmpty()) {
                    item { EmptyState(R.drawable.ic_bell, stringResource(R.string.apps_empty), stringResource(R.string.apps_empty_hint)) }
                } else {
                    // While empty the hint would repeat the empty-state text; it is shown only once the list has entries.
                    item {
                        Text(
                            pluralStringResource(R.plurals.apps_hint, apps.size, apps.size),
                            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(horizontal = AndroMacSpacing.inCard, vertical = AndroMacSpacing.s),
                        )
                    }
                    if (latest.isNotEmpty()) {
                        item { SectionHeader(stringResource(R.string.apps_latest)) }
                        itemsIndexed(latest, key = { _, row -> "latest " + row.pkg }, contentType = { _, _ -> "app" }) { index, row ->
                            AppRow(row, index, latest.size, cache, Modifier.animateItem())
                        }
                        item { SectionHeader(stringResource(R.string.apps_all)) }
                    }
                    itemsIndexed(apps, key = { _, row -> row.pkg }, contentType = { _, _ -> "app" }) { index, row ->
                        // Keep one block ahead during a scroll without walking the rest of the list.
                        val nextIndex = index + ICON_BATCH
                        if (index % ICON_BATCH == 0 && nextIndex in INITIAL_ICONS until apps.size) {
                            LaunchedEffect(cache, index) {
                                val next = apps.subList(nextIndex, minOf(nextIndex + ICON_BATCH, apps.size))
                                withContext(iconLoader) { warmIcons(cache, next) }
                            }
                        }
                        AppRow(row, index, apps.size, cache, Modifier.animateItem())
                    }
                }
            }
            picking?.let { row ->
                ChoiceDialog(row.label, modeLabels.reversed(), Store.MODE_FULL - store.modeFor(row.pkg), details = modeDetails.reversed(), onPick = {
                    store.setMode(row.pkg, Store.MODE_FULL - it)
                    AppModeSync.push(store)          // keep the list on the Mac in sync too
                    NotificationRelay.liveChanged()
                    picking = null
                }, onDismiss = { picking = null })
            }
            if (forgetting) AlertDialog(
                onDismissRequest = { forgetting = false },
                title = { Text(stringResource(R.string.apps_forget)) },
                text = { Text(stringResource(R.string.apps_forget_confirm)) },
                confirmButton = {
                    TextButton(onClick = {
                        forgetting = false
                        store.forgetApps()
                        AppModeSync.push(store)
                        NotificationRelay.liveChanged()
                        latest = emptyList()
                        load(emptyList())
                    }) { Text(stringResource(R.string.apps_forget)) }
                },
                dismissButton = { TextButton(onClick = { forgetting = false }) { Text(stringResource(android.R.string.cancel)) } },
            )
        }
    }

    @Composable
    private fun AppRow(row: Protocol.AppLabel, index: Int, count: Int, cache: LruCache<String, ImageBitmap>, modifier: Modifier) {
        val mode = modes.let { store.modeFor(row.pkg) }
        SegmentRow(
            segment = Segment(ListItemDefaults.segmentedShapes(index, count), MaterialTheme.colorScheme.surfaceContainer),
            leadingContent = {
                val icon = cache.get(row.pkg) ?: produceState<ImageBitmap?>(null, row.pkg) {
                    value = withContext(iconLoader) { loadIcon(cache, row) }
                }.value
                if (icon != null) Image(icon, null, Modifier.size(AndroMacSize.rowIcon)) else Box(Modifier.size(AndroMacSize.rowIcon))
            },
            // The default (Everything) reads quietly; restricted apps stand out in the accent colour.
            supportingContent = {
                Text(
                    stringResource(modeLabels[mode]), style = MaterialTheme.typography.labelLarge,
                    color = if (mode == Store.MODE_FULL) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.primary,
                )
            },
            modifier = modifier,
            onClick = { picking = row },
        ) { Text(row.label) }
    }

    private fun load(entries: List<Protocol.AppLabel>) {
        rows = entries
        modes++
        // Each list owns its cache so a late load cannot repopulate it after Forget.
        val cache = LruCache<String, ImageBitmap>(48)
        icons = cache
        val first = rows.take(INITIAL_ICONS)
        lifecycleScope.launch(iconLoader) { warmIcons(cache, latest + first) }
    }

    private fun CoroutineScope.warmIcons(cache: LruCache<String, ImageBitmap>, batch: List<Protocol.AppLabel>) {
        for (row in batch) {
            ensureActive()
            loadIcon(cache, row)
        }
    }

    private fun loadIcon(cache: LruCache<String, ImageBitmap>, row: Protocol.AppLabel): ImageBitmap? =
        cache.get(row.pkg) ?: runCatching {
            packageManager.getApplicationIcon(row.pkg).toBitmap().asImageBitmap()
        }.getOrNull()?.also { cache.put(row.pkg, it) }

    private fun Drawable.toBitmap(): Bitmap {
        val size = (40 * resources.displayMetrics.density).toInt()
        return Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).also {
            setBounds(0, 0, size, size)
            draw(Canvas(it))
        }
    }
}
