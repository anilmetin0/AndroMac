// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import dev.andromac.ui.theme.AndroMacSpacing

/**
 * Every question and choice in the app. The width is ours: the platform's own comes from the phone maker's
 * theme, and on Samsung phones that is the whole screen, without a margin. A title of two lines breaks evenly.
 */
@Composable
fun AppDialog(
    onDismissRequest: () -> Unit,
    title: @Composable () -> Unit,
    text: @Composable (() -> Unit)? = null,
    confirmButton: @Composable () -> Unit,
    dismissButton: @Composable (() -> Unit)? = null,
    dismissOnClickOutside: Boolean = true,
) = AlertDialog(
    onDismissRequest = onDismissRequest,
    modifier = Modifier.padding(horizontal = AndroMacSpacing.xl).widthIn(max = 400.dp).fillMaxWidth(),
    title = { ProvideTextStyle(LocalTextStyle.current.copy(lineBreak = LineBreak.Heading), title) },
    text = text,
    confirmButton = confirmButton,
    dismissButton = dismissButton,
    properties = DialogProperties(dismissOnClickOutside = dismissOnClickOutside, usePlatformDefaultWidth = false),
)
