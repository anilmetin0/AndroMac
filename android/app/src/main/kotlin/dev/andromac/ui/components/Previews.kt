// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import android.content.res.Configuration
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import dev.andromac.R
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.AndroMacTheme
import dev.andromac.ui.theme.LocalStatusColors

@Preview(name = "light", showBackground = true)
@Preview(name = "dark", uiMode = Configuration.UI_MODE_NIGHT_YES, showBackground = true)
@Preview(name = "font 1.3", fontScale = 1.3f, showBackground = true)
@Composable
private fun ComponentsPreview() {
    AndroMacTheme {
        Surface {
            Column(Modifier.padding(AndroMacSpacing.screen)) {
                ConnectionCard(
                    CardState("MacBook Pro", "Offline", LocalStatusColors.current.idle, null, "Connect now"),
                    onPrimary = {},
                )
                Row(Modifier.padding(vertical = AndroMacSpacing.l)) {
                    ActionTile("Clipboard", R.drawable.ic_clipboard, {}, Modifier.weight(1f).padding(end = AndroMacSpacing.s))
                    ActionTile("Files", R.drawable.ic_file, {}, Modifier.weight(1f), enabled = false)
                }
                GroupCard {
                    item { SwitchRow("Notifications", true, {}, subtitle = "Mirror them on the Mac", icon = R.drawable.ic_bell) }
                    item { NavRow("Clipboard", subtitle = "Auto-paste", icon = R.drawable.ic_clipboard, onClick = {}) }
                    item { StepRow(1, true, "Open AndroMac on your Mac", "Mac seen on the network") }
                }
            }
        }
    }
}
