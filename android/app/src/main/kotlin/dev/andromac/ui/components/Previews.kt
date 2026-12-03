package dev.andromac.ui.components

import android.content.res.Configuration
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import dev.andromac.R
import dev.andromac.ui.theme.AndroMacTheme
import dev.andromac.ui.theme.LocalStatusColors

@Preview(name = "light", showBackground = true)
@Preview(name = "dark", uiMode = Configuration.UI_MODE_NIGHT_YES, showBackground = true)
@Preview(name = "font 1.3", fontScale = 1.3f, showBackground = true)
@Composable
private fun ComponentsPreview() {
    AndroMacTheme {
        Surface {
            Column(Modifier.padding(16.dp)) {
                ConnectionCard(
                    CardState("MacBook Pro", "Connected", LocalStatusColors.current.ok, "192.168.1.20", "Connect now", "Disconnect"),
                    onPrimary = {}, onSecondary = {},
                )
                Row(Modifier.padding(vertical = 16.dp)) {
                    ToggleTile("Battery", R.drawable.ic_battery, true, {}, Modifier.weight(1f).padding(end = 8.dp))
                    ToggleTile("Media", R.drawable.ic_music, false, {}, Modifier.weight(1f))
                }
                GroupCard {
                    SwitchRow("Notifications", true, {}, subtitle = "Mirror them on the Mac", icon = R.drawable.ic_bell)
                    NavRow("Clipboard", subtitle = "Auto-paste", icon = R.drawable.ic_clipboard, onClick = {})
                    StepRow(true, "Open AndroMac on your Mac", "Mac seen on the network")
                }
            }
        }
    }
}
