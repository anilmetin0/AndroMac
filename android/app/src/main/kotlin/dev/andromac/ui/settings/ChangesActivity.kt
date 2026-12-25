// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.lifecycle.lifecycleScope
import dev.andromac.R
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.SegmentRow
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.setAndroMacContent
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * What changed in every release, newest first and open. The changelog comes with the APK
 * (`licenseAssets` in build.gradle.kts), so it is there offline and nothing is asked of GitHub.
 */
class ChangesActivity : ComponentActivity() {

    private class Release(val name: String, val date: String?, val lines: List<String>)

    private var releases by mutableStateOf<List<Release>>(emptyList())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val turkish = resources.configuration.locales[0].language == "tr"
        lifecycleScope.launch {
            releases = withContext(Dispatchers.IO) {
                assets.open("licenses/CHANGELOG${if (turkish) ".tr" else ""}.txt").bufferedReader().use { it.readText() }
                    .split(Regex("(?m)^## ")).drop(1).map(::release).filter { it.lines.isNotEmpty() }
            }
        }
        setAndroMacContent {
            // By name, so that a turned phone keeps what was opened. The newest starts open.
            var toggled by rememberSaveable { mutableStateOf(emptyList<String>()) }
            AndroMacScaffold(stringResource(R.string.changes_title), onBack = ::finish) {
                releases.forEachIndexed { index, release ->
                    val open = (index == 0) != (release.name in toggled)
                    item(key = release.name, contentType = "release") {
                        val turn by animateFloatAsState(if (open) 90f else 0f, MaterialTheme.motionScheme.fastSpatialSpec(), label = "chevron")
                        val state = stringResource(if (open) R.string.changes_open else R.string.changes_closed)
                        SegmentRow(
                            Modifier.animateItem().semantics { stateDescription = state },
                            onClick = { toggled = if (release.name in toggled) toggled - release.name else toggled + release.name },
                            supportingContent = release.date?.let { { Text(it) } },
                            trailingContent = { Icon(painterResource(R.drawable.ic_chevron), null, Modifier.rotate(turn)) },
                        ) { Text(release.name) }
                    }
                    if (open) items(release.lines.size, key = { "${release.name} $it" }, contentType = { "line" }) {
                        Text(
                            notesText(release.lines[it]), Modifier.animateItem().padding(horizontal = AndroMacSpacing.inCard),
                            style = MaterialTheme.typography.bodyMedium,
                            color = if (release.lines[it].startsWith("#")) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
        }
    }

    /** "2.0.0 - 2026-12-22" and what is under it, one entry for each heading, bullet or paragraph. */
    private fun release(section: String): Release {
        val (title, body) = section.split('\n', limit = 2).let { it[0].trim() to it.getOrElse(1) { "" } }
        val date = title.substringAfter(" - ", "").let { runCatching { LocalDate.parse(it) }.getOrNull() }
        val name = title.substringBefore(" - ")
        return Release(
            if (name == "Unreleased") getString(R.string.changes_next) else name,
            date?.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).withLocale(resources.configuration.locales[0])),
            // Older entries are hard-wrapped.
            body.replace(Regex("""\n *(?=[^\s#*-])"""), " ").lines().map { it.trim() }.filter { it.isNotEmpty() },
        )
    }
}
