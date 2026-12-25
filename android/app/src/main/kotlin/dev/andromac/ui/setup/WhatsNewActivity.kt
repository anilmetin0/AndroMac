// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.setup

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.core.Store
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.FeatureRow
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.supportRows
import dev.andromac.ui.settings.ChangesActivity
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.setAndroMacContent

/**
 * The highlights of a big release, once for somebody who updates; [ChangesActivity] has all of it at
 * any time. A new phone gets the setup flow instead.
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
                item { SectionHeader(stringResource(R.string.support_title)) }
                item { GroupCard { supportRows(this@WhatsNewActivity) } }
                item {
                    Row(Modifier.fillMaxWidth().padding(top = AndroMacSpacing.l), horizontalArrangement = Arrangement.SpaceBetween) {
                        TextButton(onClick = {
                            startActivity(Intent(this@WhatsNewActivity, ChangesActivity::class.java))
                            finish()
                        }) { Text(stringResource(R.string.whats_new_all)) }
                        Button(onClick = ::finish, shapes = ButtonDefaults.shapes()) { Text(stringResource(R.string.whats_new_continue)) }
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
