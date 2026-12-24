// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import dev.andromac.core.Link
import dev.andromac.R
import dev.andromac.ui.ClipHelperActivity

/**
 * Quick Settings tile: "Send clipboard to Mac".
 *
 * The tile cannot read the clipboard itself (see [ClipboardBridge] — the API 29+ focus
 * restriction), so it opens a transparent activity that takes focus. For the user it is
 * still a single tap.
 */
class ClipTile : TileService() {

    private val changed: (Link.State) -> Unit = { mainExecutor.execute(::show) }

    override fun onStartListening() = Link.addListener(changed)

    override fun onStopListening() = Link.removeListener(changed)

    private fun show() {
        qsTile?.apply {
            state = if (Link.isConnected) Tile.STATE_ACTIVE else Tile.STATE_UNAVAILABLE
            subtitle = getString(if (Link.isConnected) R.string.tile_sub_ready else R.string.state_offline)
            updateTile()
        }
    }

    override fun onClick() {
        val intent = ClipHelperActivity.getIntent(this)
        if (android.os.Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(
                android.app.PendingIntent.getActivity(
                    this, 3, intent,
                    android.app.PendingIntent.FLAG_IMMUTABLE or android.app.PendingIntent.FLAG_UPDATE_CURRENT,
                )
            )
        } else {
            // Below 34 the PendingIntent overload does not exist; the Intent one is gated here.
            @Suppress("DEPRECATION", "StartActivityAndCollapseDeprecated")
            startActivityAndCollapse(intent)
        }
    }
}
