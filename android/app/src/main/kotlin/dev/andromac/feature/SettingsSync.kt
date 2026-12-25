// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.SettingState
import dev.andromac.core.SharedSetting
import dev.andromac.core.Store
import org.json.JSONObject

/** The switches this phone shares with its Mac: moved on one, they move on the other (PROTOCOL §5 `settings`). */
object SettingsSync {

    /** Moved by the user on this phone. */
    @Synchronized
    fun set(store: Store, setting: SharedSetting, on: Boolean) {
        val old = store.shared(setting)
        if (old.on == on) return
        store.setShared(setting, old.moved(on, System.currentTimeMillis()))
        // First the switch: the Mac drops what arrives while its own is still off.
        push(store)
        apply(setting, on)
    }

    fun push(store: Store) {
        if (Link.isConnected && store.sharesSettings) Link.send(Protocol.settings(SharedSetting.entries.associateWith(store::shared)))
    }

    /** What the Mac has. Not answered: it applies the same rule to what this phone sent. */
    @Synchronized
    fun merge(store: Store, msg: JSONObject) {
        if (!store.sharesSettings) return
        for (setting in SharedSetting.entries) {
            val theirs = SettingState.read(msg.opt(setting.wire)) ?: continue
            val mine = store.shared(setting)
            val state = mine.merged(theirs)
            if (state == mine) continue
            store.setShared(setting, state)
            if (state.on != mine.on) apply(setting, state.on)
        }
    }

    private fun apply(setting: SharedSetting, on: Boolean) = when (setting) {
        SharedSetting.NOTIFICATIONS -> if (on) NotificationRelay.pushExisting() else Unit
        SharedSetting.CLIPBOARD, SharedSetting.FILES -> Unit        // read at every copy and every file
        SharedSetting.AUTO_CONNECT -> Unit     // read before every dial; a link that is up stays
        SharedSetting.REMOTE -> Unit           // the Mac opens the way and says where it is
        SharedSetting.MEDIA -> {
            MediaBridge.settingChanged()
            Link.refresh()          // the Mac's song in this phone's controls follows the same switch
        }
        SharedSetting.LIVE -> NotificationRelay.liveChanged()
        SharedSetting.BATTERY -> BatteryReporter.settingChanged()
    }
}
