// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.lifecycleScope
import dev.andromac.R
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.setAndroMacContent
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** The license texts the APK carries (`licenseAssets` in build.gradle.kts), readable without unpacking it. */
class LicensesActivity : ComponentActivity() {

    private var files by mutableStateOf<List<Pair<String, List<String>>>>(emptyList())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val libraries = getString(R.string.licenses_libraries)
        lifecycleScope.launch {
            files = withContext(Dispatchers.IO) {
                listOf("NOTICE" to "AndroMac", "THIRD-PARTY-NOTICES" to libraries, "LICENSE" to "GNU GPL 3.0",
                    "Apache-2.0" to "Apache License 2.0", "THIRD-PARTY-IROH" to "iroh").map { (file, title) ->
                    title to assets.open("licenses/$file.txt").bufferedReader().use { it.readText() }.trim()
                        // The files are hard-wrapped: a line of 60 or more characters goes on in the next.
                        .replace(Regex("""\n(?<=[^\n]{60}\n) *(?=[^\s|#*-])"""), " ")
                        // By paragraph: the list lays out only what is on the screen.
                        .split(Regex("\\n\\s*\\n"))
                }
            }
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
