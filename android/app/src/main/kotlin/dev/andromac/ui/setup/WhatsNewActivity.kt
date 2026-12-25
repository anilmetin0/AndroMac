// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.setup

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.core.Store
import dev.andromac.feature.UpdateCheck
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.FeatureRow
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.settings.openReleasePage
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.setAndroMacContent

/**
 * The highlights of a big release, once for somebody who updates; Settings has it again. A new
 * phone gets the setup flow instead.
 */
class WhatsNewActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Store(this).whatsNewSeen = VERSION
        setAndroMacContent {
            AndroMacScaffold(stringResource(R.string.whats_new_title, VERSION), onBack = ::finish) {
                item {
                    GroupCard {
                        item { FeatureRow(R.drawable.ic_open, R.string.whats_new_windows, R.string.whats_new_windows_body) }
                        item { FeatureRow(R.drawable.ic_timer, R.string.whats_new_live, R.string.whats_new_live_body) }
                        item { FeatureRow(R.drawable.ic_call, R.string.whats_new_calls, R.string.whats_new_calls_body) }
                        item { FeatureRow(R.drawable.ic_keyboard, R.string.whats_new_remote, R.string.whats_new_remote_body) }
                        item { FeatureRow(R.drawable.ic_wifi, R.string.whats_new_away, R.string.whats_new_away_body) }
                    }
                }
                item {
                    Row(Modifier.fillMaxWidth().padding(top = AndroMacSpacing.l), horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
                        val height = Modifier.heightIn(min = AndroMacSize.bottomAction)
                        TextButton(onClick = {
                            val turkish = resources.configuration.locales[0].language == "tr"
                            openReleasePage("https://github.com/${UpdateCheck.REPO}/blob/main/CHANGELOG${if (turkish) ".tr" else ""}.md")
                        }, height) { Text(stringResource(R.string.whats_new_all)) }
                        Button(onClick = ::finish, height.weight(1f)) { Text(stringResource(R.string.whats_new_continue)) }
                    }
                }
            }
        }
    }

    companion object {
        /** The release the rows above are about. Raise it together with them. */
        const val VERSION = "2.0"
    }
}
