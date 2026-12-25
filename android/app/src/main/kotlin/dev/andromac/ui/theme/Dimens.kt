// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.theme

import androidx.compose.ui.unit.dp

/** One spacing scale for every screen: 4, 8, 12, 16, 24 dp. */
object AndroMacSpacing {
    val xs = 4.dp
    val s = 8.dp
    val m = 12.dp
    val l = 16.dp
    val xl = 24.dp

    /** Left and right edge of every screen, and the gap between its cards. */
    val screen = l
    /** Horizontal padding of text that sits inside a card, as list rows have it. */
    val inCard = l
}

object AndroMacSize {
    val icon = 24.dp
    val rowIcon = 40.dp
    val cardIcon = 48.dp
    val cardMark = 30.dp
    /** An app icon or a device in the middle of a page. */
    val mark = 56.dp
    /** The main button of a page, and the tiles on the home screen. */
    val bottomAction = 48.dp
}
