// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import dev.andromac.R
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.setAndroMacContent

/** The license texts the APK carries (`licenseAssets` in build.gradle.kts), readable without unpacking it. */
class LicensesActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val files = listOf("NOTICE" to "AndroMac", "THIRD-PARTY-NOTICES" to getString(R.string.licenses_libraries),
            "LICENSE" to "GNU GPL 3.0", "Apache-2.0" to "Apache License 2.0").map { (file, title) ->
            // By paragraph: the list lays out only what is on the screen.
            title to assets.open("licenses/$file.txt").bufferedReader().use { it.readText() }.trim().split(Regex("\\n\\s*\\n"))
        }
        setAndroMacContent {
            AndroMacScaffold(stringResource(R.string.licenses_title), onBack = ::finish) {
                for ((title, paragraphs) in files) {
                    item { SectionHeader(title) }
                    items(paragraphs.size) {
                        Text(paragraphs[it], style = MaterialTheme.typography.bodySmall,
                            modifier = Modifier.padding(horizontal = AndroMacSpacing.inCard, vertical = AndroMacSpacing.s))
                    }
                }
            }
        }
    }
}
