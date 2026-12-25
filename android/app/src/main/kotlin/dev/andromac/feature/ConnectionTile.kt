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
 * Quick Settings tile: the connection on and off. Off is the same Disconnect as on the home screen:
 * it holds until the tile, the notification or the app connects again, an hour at most.
 */
class ConnectionTile : TileService() {

    private val changed: (Link.State) -> Unit = { mainExecutor.execute(::show) }

    /** The current state comes at once, a change while the shade is open as it happens. */
    override fun onStartListening() = Link.addListener(changed)

    override fun onStopListening() = Link.removeListener(changed)

    private fun show() {
        val store = Store(this)
        qsTile?.apply {
            state = when {
                !store.isPaired -> Tile.STATE_UNAVAILABLE
                Link.resting -> Tile.STATE_INACTIVE
                else -> Tile.STATE_ACTIVE
            }
            subtitle = getString(
                when {
                    !store.isPaired -> R.string.state_unpaired
                    Link.resting -> R.string.state_disconnected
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
        val click = Runnable { LinkService.start(this, if (Link.isConnected) LinkService.ACTION_DISCONNECT else LinkService.ACTION_CONNECT) }
        // A disconnected phone cannot be found from the Mac, so whoever holds it locked may not do that.
        if (isLocked && Link.isConnected) unlockAndRun(click) else click.run()
    }
}
