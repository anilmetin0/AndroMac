// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import org.json.JSONObject

/** The switches the phone and the Mac both have (PROTOCOL §5 `settings`): the name on the wire and the one stored here. */
enum class SharedSetting(val wire: String, val pref: String, val byDefault: Boolean = true) {
    NOTIFICATIONS("notifications", "sync_notifications"),
    CLIPBOARD("clipboard", "sync_clipboard"),
    MEDIA("media", "sync_media"),
    LIVE("live", "sync_live"),
    BATTERY("battery", "sync_battery"),
    FILES("files", "file_transfer"),
    /** The phone dials by itself. Off: only after Connect, on either side. */
    AUTO_CONNECT("auto_connect", "connects_itself"),
    /** The way in from other networks (§7), the one that has to be asked for. */
    REMOTE("remote", "remote_access", byDefault = false),
}

/** [changed] is when the user last moved it, in ms; 0 if never. */
data class SettingState(val on: Boolean, val changed: Long) {

    fun json(): JSONObject = JSONObject().put("on", on).put("ts", changed)

    /** Moved here, by hand: newer than what it replaces even if the other device's clock is ahead. */
    fun moved(on: Boolean, now: Long) = SettingState(on, maxOf(now, changed + 1))

    /** The newer change counts on both devices. Off on either already meant off, so it settles a tie. */
    fun merged(other: SettingState): SettingState = when {
        other.changed != changed -> if (other.changed > changed) other else this
        other.on -> this
        else -> other
    }

    companion object {
        /** Whole numbers up to here survive any JSON reader. */
        private const val LATEST = 1L shl 53

        fun read(raw: Any?): SettingState? {
            val on = (raw as? JSONObject)?.opt("on") as? Boolean ?: return null
            val ts = when (val value = raw.opt("ts")) {
                is Int -> value.toLong()
                is Long -> value
                else -> return null
            }
            return SettingState(on, ts).takeIf { ts in 0..LATEST }
        }
    }
}
