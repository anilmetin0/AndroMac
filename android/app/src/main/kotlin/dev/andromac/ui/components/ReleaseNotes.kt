// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import androidx.compose.foundation.layout.Column
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import dev.andromac.R

/** Long notes show this many lines until Show all. */
private const val NOTES_FOLDED = 6

/**
 * The notes, folded to [NOTES_FOLDED] lines with Show all / Show less under them when they are
 * longer; short notes show whole and the toggle stays hidden. The same text again (a refresh on
 * download progress) keeps whatever the user opened.
 */
@Composable
fun ReleaseNotes(text: AnnotatedString, modifier: Modifier = Modifier) {
    if (text.isEmpty()) return
    var folded by remember(text.text) { mutableStateOf(true) }
    var cut by remember(text.text) { mutableStateOf(false) }
    Column(modifier) {
        Text(
            text,
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = if (folded) NOTES_FOLDED else Int.MAX_VALUE,
            overflow = TextOverflow.Ellipsis,
            // Only a folded text that was cut short needs the toggle.
            onTextLayout = { if (folded) cut = it.hasVisualOverflow },
        )
        if (cut || !folded) {
            TextButton(onClick = { folded = !folded }) {
                Text(stringResource(if (folded) R.string.update_notes_more else R.string.update_notes_less))
            }
        }
    }
}
