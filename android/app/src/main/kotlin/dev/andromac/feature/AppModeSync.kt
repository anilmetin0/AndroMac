// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import dev.andromac.core.Link
import dev.andromac.core.Store

/**
 * Mirrors the app modes to the Mac. The Mac uses them to show which apps are muted and to
 * mute or unmute an app straight from a notification.
 *
 * The filter itself still runs ON THE PHONE (PROTOCOL §6.6); this list exists only for
 * display and for remote changes.
 */
object AppModeSync {

    fun push(store: Store) {
        if (!Link.isConnected) return
        Link.sendAppModes(store.appsByLabel, store.appModes)
    }
}
