// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import android.app.Application
import dev.andromac.feature.Updater

/**
 * The process entry. Its only job: the automatic update counts the app's started screens, and
 * only a count that starts before the first screen exists is a true one ([Updater.watchScreens]).
 */
class App : Application() {
    override fun onCreate() {
        super.onCreate()
        Updater.watchScreens(this)
    }
}
