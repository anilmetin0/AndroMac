// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac

import android.app.Application
import android.os.Build
import dev.andromac.core.Journal
import dev.andromac.feature.Updater

/**
 * The process entry: the log opens before anything can fail, and the automatic update counts the app's started screens, and
 * only a count that starts before the first screen exists is a true one ([Updater.watchScreens]).
 */
class App : Application() {
    override fun onCreate() {
        super.onCreate()
        Journal.open(this)
        Journal.i("started, ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE}) on Android ${Build.VERSION.RELEASE}")
        Updater.watchScreens(this)
    }
}
