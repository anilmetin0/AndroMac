// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.main

import android.content.ContextWrapper
import androidx.activity.ComponentActivity
import androidx.compose.runtime.Composable

/**
 * What a tab of [dev.andromac.ui.HomeActivity] shows besides the home screen itself. It is kept while
 * the app is open, so a tab comes back at once; [onShow] and [onHide] stand for an activity's start and stop.
 */
internal abstract class Page(protected val activity: ComponentActivity) : ContextWrapper(activity) {
    open fun onShow() = Unit
    open fun onHide() = Unit
    @Composable abstract fun Content()
}
