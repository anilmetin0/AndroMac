// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.setup

import android.os.Build
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.window.DialogWindowProvider

/**
 * Inside a dialog that approves something: another app must not paint a false pairing code over it,
 * nor sit under the tap. Before Android 12 only the taps can be protected.
 */
@Composable
fun GuardApproval() {
    val window = (LocalView.current.parent as DialogWindowProvider).window
    SideEffect {
        if (Build.VERSION.SDK_INT >= 31) window.setHideOverlayWindows(true)
        window.decorView.filterTouchesWhenObscured = true
    }
}
