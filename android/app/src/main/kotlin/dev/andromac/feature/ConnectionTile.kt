// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Store
import dev.andromac.net.LinkService

/**
 * Quick Settings tile: the connection on and off. It flips the same auto-connect switch as the
 * Connection screen, so "off" stays off until the tile, the notification or the app turns it back.
 */
class ConnectionTile : TileService() {

    override fun onStartListening() {
        val store = Store(this)
        qsTile?.apply {
            state = when {
                !store.isPaired -> Tile.STATE_UNAVAILABLE
                else -> Tile.STATE_ACTIVE
            }
            subtitle = getString(
                when {
                    !store.isPaired -> R.string.state_unpaired
                    Link.isConnected -> R.string.state_connected
                    else -> R.string.state_waiting_mac
                }
            )
            updateTile()
        }
    }

    override fun onClick() {
        val store = Store(this)
        if (!store.isPaired) return
        // Auto-connect is always on, so the tile is "Connect now".
        LinkService.start(this, LinkService.ACTION_CONNECT)
        onStartListening()
    }
}
