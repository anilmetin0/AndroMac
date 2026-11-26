package dev.andromac.ui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.core.Store
import dev.andromac.feature.AppModeSync
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.theme.setAndroMacContent

/**
 * The apps that have posted a notification, each with its three tiers.
 *
 * The tier is enforced on the phone: a notification from an OFF app is never sent, and the
 * content of a TITLE-ONLY app never leaves the phone (PROTOCOL §6.6).
 */
class AppsActivity : ComponentActivity() {

    private lateinit var store: Store
    private val main = Handler(Looper.getMainLooper())

    private class AppRow(val pkg: String, val label: String)

    private var rows by mutableStateOf<List<AppRow>>(emptyList())
    /** Bumped when a tier changes, so the list reads the stored tiers again. */
    private var modes by mutableIntStateOf(0)
    private val icons = mutableStateMapOf<String, ImageBitmap>()
    private var picking by mutableStateOf<AppRow?>(null)
    private var forgetting by mutableStateOf(false)

    private val modeLabels by lazy {
        listOf(R.string.mode_off, R.string.mode_title_only, R.string.mode_full)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        load()
        setAndroMacContent {
            var menu by androidx.compose.runtime.remember { mutableStateOf(false) }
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
                spacing = 2.dp,
            ) {
                if (rows.isEmpty()) {
                    item {
                        Text(
                            stringResource(R.string.apps_empty), style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(16.dp),
                        )
                    }
                } else {
                    // While empty the hint would repeat the empty-state text; it is shown only once the list has entries.
                    item {
                        Text(
                            pluralStringResource(R.plurals.apps_hint, rows.size, rows.size),
                            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(start = 8.dp, end = 8.dp, bottom = 14.dp),
                        )
                    }
                    itemsIndexed(rows, key = { _, row -> row.pkg }) { index, row ->
                        val mode = modes.let { store.modeFor(row.pkg) }
                        ListItem(
                            supportingContent = { Text(row.pkg, maxLines = 1, overflow = TextOverflow.MiddleEllipsis) },
                            leadingContent = {
                                val icon = icons[row.pkg]
                                if (icon != null) Image(icon, null, Modifier.size(40.dp)) else Box(Modifier.size(40.dp))
                            },
                            // The default (Full) reads quietly; restricted apps stand out in the accent colour.
                            trailingContent = {
                                Text(
                                    stringResource(modeLabels[mode]), style = MaterialTheme.typography.labelLarge,
                                    color = if (mode == Store.MODE_FULL) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.primary,
                                )
                            },
                            colors = ListItemDefaults.colors(containerColor = MaterialTheme.colorScheme.surfaceContainer),
                            // One rounded group: the first and last row carry the 28 dp corners, the rest 4 dp.
                            modifier = Modifier.animateItem().clip(
                                RoundedCornerShape(
                                    topStart = if (index == 0) 28.dp else 4.dp, topEnd = if (index == 0) 28.dp else 4.dp,
                                    bottomStart = if (index == rows.lastIndex) 28.dp else 4.dp, bottomEnd = if (index == rows.lastIndex) 28.dp else 4.dp,
                                )
                            ).clickable(role = Role.Button) { picking = row },
                        ) { Text(row.label, maxLines = 1, overflow = TextOverflow.Ellipsis) }
                    }
                }
            }
            picking?.let { row ->
                val current = store.modeFor(row.pkg)
                AlertDialog(
                    onDismissRequest = { picking = null },
                    title = { Text(row.label) },
                    text = {
                        Column(Modifier.selectableGroup()) {
                            modeLabels.forEachIndexed { which, label ->
                                Row(
                                    Modifier.fillMaxWidth().selectable(selected = which == current, role = Role.RadioButton) {
                                        store.setMode(row.pkg, which)
                                        AppModeSync.push(store)          // keep the list on the Mac in sync too
                                        modes++
                                        picking = null
                                    }.padding(vertical = 4.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    RadioButton(selected = which == current, onClick = null)
                                    Text(stringResource(label), Modifier.padding(start = 16.dp))
                                }
                            }
                        }
                    },
                    confirmButton = {},
                    dismissButton = { TextButton(onClick = { picking = null }) { Text(stringResource(android.R.string.cancel)) } },
                )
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
                        load()
                    }) { Text(stringResource(R.string.apps_forget)) }
                },
                dismissButton = { TextButton(onClick = { forgetting = false }) { Text(stringResource(android.R.string.cancel)) } },
            )
        }
        preloadIcons(rows)
    }

    private fun load() {
        rows = store.seenApps.entries.map { AppRow(it.key, it.value) }.sortedBy { it.label.lowercase() }
        modes++
    }

    /**
     * Icons are loaded in the background. Calling `PackageManager.getApplicationIcon` while
     * drawing makes scrolling stutter: rasterizing adaptive icons is not cheap.
     */
    private fun preloadIcons(rows: List<AppRow>) {
        Thread({
            val loaded = HashMap<String, ImageBitmap>(rows.size)
            for (row in rows) {
                runCatching { packageManager.getApplicationIcon(row.pkg).toBitmap() }
                    .getOrNull()?.let { loaded[row.pkg] = it.asImageBitmap() }
            }
            main.post { if (!isFinishing) icons.putAll(loaded) }
        }, "andromac-icons").apply { isDaemon = true }.start()
    }

    private fun Drawable.toBitmap(): Bitmap {
        val size = (40 * resources.displayMetrics.density).toInt()
        return Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888).also {
            setBounds(0, 0, size, size)
            draw(Canvas(it))
        }
    }
}
