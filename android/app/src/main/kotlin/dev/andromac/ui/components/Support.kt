// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.components

import android.app.Activity
import androidx.compose.material3.Text
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.feature.UpdateCheck
import dev.andromac.ui.settings.openReleasePage

/**
 * How to support AndroMac: rows to come across, never a dialog that asks. Once the app is public on
 * Google Play, the second row opens its page there.
 */
fun GroupScope.supportRows(activity: Activity) {
    item {
        NavRow(stringResource(R.string.support_star), subtitle = stringResource(R.string.support_star_note), icon = R.drawable.ic_star, outside = true) {
            activity.openReleasePage("https://github.com/${UpdateCheck.REPO}")
        }
    }
    item {
        SegmentRow(
            supportingContent = { Text(stringResource(R.string.support_play_soon)) },
            leadingContent = if (compactTextLayout()) null else ({ IconBox(R.drawable.ic_play) }),
        ) { Text(stringResource(R.string.support_play)) }
    }
}
