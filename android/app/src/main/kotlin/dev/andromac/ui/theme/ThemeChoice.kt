// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.theme

import android.app.UiModeManager
import android.content.Context
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.annotation.StringRes
import dev.andromac.R
import dev.andromac.core.Store

/**
 * Settings › Theme. Android 12 and later keep it for the app and give it to every screen, also before the
 * first one draws; it cannot be read back, so [Store] remembers it for the settings page. Older versions
 * have no such thing and follow the system.
 */
enum class ThemeChoice(@param:StringRes val title: Int, private val mode: Int) {
    SYSTEM(R.string.theme_system, UiModeManager.MODE_NIGHT_AUTO),
    LIGHT(R.string.theme_light, UiModeManager.MODE_NIGHT_NO),
    DARK(R.string.theme_dark, UiModeManager.MODE_NIGHT_YES);

    @RequiresApi(Build.VERSION_CODES.S)
    fun use(ctx: Context) {
        Store(ctx).theme = name
        ctx.getSystemService(UiModeManager::class.java).setApplicationNightMode(mode)
    }

    companion object {
        fun current(store: Store) = entries.firstOrNull { it.name == store.theme } ?: SYSTEM
    }
}
