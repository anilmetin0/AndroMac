// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.graphics.BitmapFactory
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import androidx.lifecycle.lifecycleScope
import dev.andromac.R
import dev.andromac.feature.UpdateCheck
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.NoteText
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.Segment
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
        val language = resources.configuration.locales[0]
        lifecycleScope.launch {
            releases = withContext(Dispatchers.IO) {
                val files = assets.list("licenses").orEmpty()
                val file = listOf(language.toLanguageTag(), language.language).map { "CHANGELOG.$it.txt" }.firstOrNull { it in files } ?: "CHANGELOG.txt"
                assets.open("licenses/$file").bufferedReader().use { it.readText() }
                    .split(Regex("(?m)^## ")).drop(1).map(::release).filter { it.lines.isNotEmpty() }
            }
        }
        setAndroMacContent {
            // By name, so that a turned phone keeps what was opened. The newest starts open.
            var toggled by rememberSaveable { mutableStateOf(emptyList<String>()) }
            AndroMacScaffold(stringResource(R.string.changes_title), onBack = ::finish, spacing = ListItemDefaults.SegmentedGap) {
                releases.forEachIndexed { index, release ->
                    val open = (index == 0) != (release.name in toggled)
                    item(key = release.name, contentType = "release") {
                        val turn by animateFloatAsState(if (open) 90f else 0f, MaterialTheme.motionScheme.fastSpatialSpec(), label = "chevron")
                        val state = stringResource(if (open) R.string.changes_open else R.string.changes_closed)
                        SegmentRow(
                            Modifier.animateItem().padding(top = if (index == 0) 0.dp else AndroMacSpacing.s).semantics { stateDescription = state },
                            onClick = { toggled = if (release.name in toggled) toggled - release.name else toggled + release.name },
                            supportingContent = release.date?.let { { Text(it) } },
                            trailingContent = { Icon(painterResource(R.drawable.ic_chevron), null, Modifier.rotate(turn)) },
                        ) { Text(release.name) }
                    }
                    if (open) items(release.lines.size, key = { "${release.name} $it" }, contentType = { release.lines[it].take(1) }) { at ->
                        val line = release.lines[at]
                        when {
                            line.startsWith("#") -> Heading(line.trimStart('#').trim(), Modifier.animateItem())
                            line.startsWith("![") -> Picture(line, Modifier.animateItem())
                            line.startsWith("- ") -> Change(line, release.place(at), Modifier.animateItem())
                            else -> NoteText(notesText(line).text, Modifier.animateItem().padding(top = AndroMacSpacing.m))
                        }
                    }
                }
            }
        }
    }

    /** The heading, with a sign for the ones every release uses. */
    @Composable
    private fun Heading(text: String, modifier: Modifier) = Row(
        modifier.padding(start = AndroMacSpacing.inCard, top = AndroMacSpacing.l, bottom = AndroMacSpacing.xs),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s),
    ) {
        HEADINGS.entries.firstOrNull { text in it.value }?.let {
            Icon(painterResource(it.key), null, Modifier.size(20.dp), tint = MaterialTheme.colorScheme.primary)
        }
        Text(text, Modifier.semantics { heading() }, color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.titleMedium)
    }

    /** "![What it shows](https://…/apps-en.webp)", from the copy in the APK. */
    @Composable
    private fun Picture(line: String, modifier: Modifier) {
        val (label, name) = PICTURE.matchEntire(line)?.destructured ?: return
        val picture by produceState<ImageBitmap?>(null, name) {
            value = withContext(Dispatchers.IO) { runCatching { assets.open("changes/$name").use(BitmapFactory::decodeStream)?.asImageBitmap() }.getOrNull() }
        }
        Surface(modifier.fillMaxWidth().padding(vertical = AndroMacSpacing.xs), shape = MaterialTheme.shapes.large, color = MaterialTheme.colorScheme.surfaceContainerLow) {
            // Its place is kept, so that the page does not move when it comes.
            Box(Modifier.aspectRatio(1.6f)) { picture?.let { Image(it, label, Modifier.fillMaxSize(), contentScale = ContentScale.Crop) } }
        }
    }

    /** Which of the changes under one heading this is, and how many there are: the shape of its card. */
    private fun Release.place(at: Int): Pair<Int, Int> {
        var first = at
        while (first > 0 && lines[first - 1].startsWith("- ")) first--
        var last = at
        while (last < lines.lastIndex && lines[last + 1].startsWith("- ")) last++
        return at - first to last - first + 1
    }

    /** "**Subject.** What changed": the subject is the row's title. One without a subject is all text. */
    @Composable
    private fun Change(line: String, place: Pair<Int, Int>, modifier: Modifier) {
        val lead = LEAD.matchAt(line, 2)
        val text = UpdateCheck.inline(line.substring(lead?.range?.last?.plus(1) ?: 2).trim())
        val body = @Composable { Text(text, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant) }
        SegmentRow(
            modifier, segment = Segment(ListItemDefaults.segmentedShapes(place.first, place.second), MaterialTheme.colorScheme.surfaceContainerLow),
            supportingContent = if (lead != null && text.isNotEmpty()) body else null,
        ) { if (lead != null) Text(UpdateCheck.inline(lead.groupValues[1]).trimEnd('.'), style = MaterialTheme.typography.titleSmall) else body() }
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
            body.replace(Regex("""\n *(?=[^\s#*!-])"""), " ").lines().map { it.trim() }.filter { it.isNotEmpty() },
        )
    }
}

private val PICTURE = Regex("""!\[([^]]*)]\(\S*/([\w-]+\.webp)\)""")

/** The headings every release uses. */
private val HEADINGS = mapOf(
    R.drawable.ic_star to setOf("Highlights", "Öne çıkanlar"),
    R.drawable.ic_laptop to setOf("On the Mac", "Mac'te"),
    R.drawable.ic_phone to setOf("On the phone", "Telefonda"),
    R.drawable.ic_tune to setOf("Both", "İkisinde de"),
    R.drawable.ic_timer to setOf("Faster", "Daha hızlı"),
    R.drawable.ic_info to setOf("Changed", "Değişenler"),
    R.drawable.ic_lock to setOf("Security", "Güvenlik"),
    R.drawable.ic_check to setOf("Fixed", "Düzeltilenler"),
    R.drawable.ic_update to setOf("After the update", "Güncellemeden sonra"),
)
