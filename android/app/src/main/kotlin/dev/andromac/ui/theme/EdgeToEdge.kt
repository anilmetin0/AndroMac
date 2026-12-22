// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.theme

import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.Composable

/** Every screen's entry: edge-to-edge bars and the AndroMac theme around [content]. */
fun ComponentActivity.setAndroMacContent(content: @Composable () -> Unit) {
    enableEdgeToEdge()
    setContent { AndroMacTheme(content) }
}
