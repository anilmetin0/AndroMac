// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.widget.ImageView
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import dev.andromac.R
import dev.andromac.ui.theme.AndroMacSpacing

/** The icons to choose from; each is an `activity-alias` in the manifest and one is enabled. */
enum class LauncherIcon(private val alias: String, @param:DrawableRes val icon: Int, @param:StringRes val title: Int) {
    NAVY("MainActivity", R.mipmap.ic_launcher, R.string.icon_navy),
    TEAL("TealIcon", R.mipmap.ic_launcher_teal, R.string.icon_teal),
    FOREST("ForestIcon", R.mipmap.ic_launcher_forest, R.string.icon_forest),
    SUNSET("SunsetIcon", R.mipmap.ic_launcher_sunset, R.string.icon_sunset),
    GRAPHITE("GraphiteIcon", R.mipmap.ic_launcher_graphite, R.string.icon_graphite),
    LIGHT("LightIcon", R.mipmap.ic_launcher_light, R.string.icon_light);

    private fun component(ctx: Context) = ComponentName(ctx, "dev.andromac.ui.$alias")

    /** Enables this one first: with none enabled the app would be gone from the launcher. */
    private fun use(ctx: Context) {
        val pm = ctx.packageManager
        val states = listOf(this to PackageManager.COMPONENT_ENABLED_STATE_ENABLED) +
            (entries - this).map { it to PackageManager.COMPONENT_ENABLED_STATE_DISABLED }
        if (Build.VERSION.SDK_INT >= 33) {
            pm.setComponentEnabledSettings(states.map { (icon, state) ->
                PackageManager.ComponentEnabledSetting(icon.component(ctx), state, PackageManager.DONT_KILL_APP)
            })
        } else {
            for ((icon, state) in states) pm.setComponentEnabledSetting(icon.component(ctx), state, PackageManager.DONT_KILL_APP)
        }
    }

    companion object {
        /** Chosen, and used once the app is out of sight: Android closes the screens a disabled entry opened. */
        private var picked: LauncherIcon? = null

        fun pick(icon: LauncherIcon) { picked = icon }

        fun applyPick(ctx: Context) {
            picked?.use(ctx)
            picked = null
        }

        fun current(ctx: Context) = picked ?: entries.firstOrNull {
            ctx.packageManager.getComponentEnabledSetting(it.component(ctx)) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        } ?: NAVY
    }
}

@Composable
fun LauncherIconDialog(current: LauncherIcon, onPick: (LauncherIcon) -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.settings_icon)) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()).selectableGroup()) {
                for (icon in LauncherIcon.entries) {
                    Row(
                        Modifier.fillMaxWidth().clip(MaterialTheme.shapes.medium)
                            .selectable(icon == current, role = Role.RadioButton) { onPick(icon) }
                            .padding(vertical = AndroMacSpacing.s),
                        horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.l),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        // Masked to the launcher's own shape: an adaptive icon has no Compose painter.
                        AndroidView(factory = { ImageView(it).apply { setImageResource(icon.icon) } }, modifier = Modifier.size(56.dp))
                        Text(stringResource(icon.title), Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
                        RadioButton(selected = icon == current, onClick = null)
                    }
                }
                Text(
                    stringResource(R.string.settings_icon_note), Modifier.padding(top = AndroMacSpacing.s),
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text(stringResource(android.R.string.cancel)) } },
    )
}
