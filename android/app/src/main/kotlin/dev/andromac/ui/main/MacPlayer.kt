// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.main

import android.graphics.Bitmap
import android.text.format.DateUtils
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.animation.Crossfade
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.IconToggleButton
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.SliderState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import dev.andromac.R
import dev.andromac.core.Protocol
import dev.andromac.feature.macCover
import dev.andromac.ui.components.compactTextLayout
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing
import kotlinx.coroutines.delay

/** What plays on the Mac and its buttons: the same on the home screen and on the Mac's own page. */
@Composable
internal fun Player(track: Protocol.MacTrack?, canPlay: Boolean, mustAsk: Boolean, onPlayer: (key: String) -> Unit, onSeek: (Double) -> Unit) {
    val art = remember(track?.art) { track?.art?.macCover() }
    if (track == null || art == null) return Controls(track, null, canPlay, mustAsk, onPlayer, onSeek)
    val colors = remember(art) { art.melted().asImageBitmap() }
    val scheme = MaterialTheme.colorScheme
    Box {
        Crossfade(colors, Modifier.matchParentSize(), label = "cover") {
            Image(it, null, Modifier.fillMaxSize(), contentScale = ContentScale.FillBounds, filterQuality = FilterQuality.High)
        }
        // White stays readable over the lightest cover.
        Box(Modifier.matchParentSize().background(Color.Black.copy(alpha = .55f)))
        MaterialTheme(scheme.copy(
            onSurface = Color.White, onSurfaceVariant = Color.White.copy(alpha = .85f), primary = Color.White,
            secondaryContainer = Color.White.copy(alpha = .24f), onSecondaryContainer = Color.White,
        )) {
            CompositionLocalProvider(LocalContentColor provides Color.White) {
                Controls(track, remember(art) { art.asImageBitmap() }, canPlay, mustAsk, onPlayer, onSeek)
            }
        }
    }
}

@Composable
private fun Controls(
    track: Protocol.MacTrack?, cover: ImageBitmap?, canPlay: Boolean, mustAsk: Boolean, onPlayer: (key: String) -> Unit, onSeek: (Double) -> Unit,
) {
    var pressed by remember { mutableStateOf(false) }
    val name: @Composable (Modifier) -> Unit = { modifier -> Row(modifier, Arrangement.spacedBy(AndroMacSpacing.m), Alignment.CenterVertically) {
        if (cover != null) Crossfade(cover, label = "art") {
            Image(it, null, Modifier.size(AndroMacSize.mark).clip(MaterialTheme.shapes.medium), contentScale = ContentScale.Crop)
        }
        Column(Modifier.semantics(mergeDescendants = true) {}) {
            Text(track?.title ?: stringResource(R.string.control_player), style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (!track?.artist.isNullOrEmpty()) Text(
                track.artist, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
        }
    } }
    val buttons: @Composable () -> Unit = {
        if (canPlay || mustAsk) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.xs)) {
            val press = { key: String -> pressed = !canPlay; onPlayer(key) }
            val order = track?.order?.takeIf { canPlay }
            if (order != null) Mode(R.drawable.ic_shuffle, R.string.control_shuffle, order.shuffle) { press("shuffle") }
            IconButton(onClick = { press("previous") }) { Icon(painterResource(R.drawable.ic_skip_previous), stringResource(R.string.control_previous)) }
            FilledTonalIconButton(onClick = { press("play") }, shapes = IconButtonDefaults.shapes()) {
                Icon(
                    painterResource(when (track?.playing) {
                        true -> R.drawable.ic_pause
                        false -> R.drawable.ic_play
                        null -> R.drawable.ic_play_pause
                    }),
                    stringResource(R.string.control_play),
                )
            }
            IconButton(onClick = { press("next") }) { Icon(painterResource(R.drawable.ic_skip_next), stringResource(R.string.control_next)) }
            if (order != null) Mode(
                if (order.repeat == Protocol.MacTrack.Repeat.ONE) R.drawable.ic_repeat_one else R.drawable.ic_repeat,
                R.string.control_repeat, order.repeat != Protocol.MacTrack.Repeat.OFF,
            ) { press("repeat") }
        }
    }
    Column(Modifier.padding(horizontal = AndroMacSpacing.inCard, vertical = AndroMacSpacing.m), verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.xs)) {
        val place = track?.place
        // Without a bar the buttons sit beside the name; large text needs the whole line for it.
        if (place == null && !compactTextLayout()) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
            name(Modifier.weight(1f))
            buttons()
        } else {
            name(Modifier)
            if (place != null) SeekBar(track, place, onSeek, between = buttons) else buttons()
        }
        if (pressed && !canPlay && mustAsk) AllowOnMac()
    }
}

/** Shuffle or repeat: a plate behind it while it is on. */
@Composable
private fun Mode(@DrawableRes icon: Int, @StringRes label: Int, on: Boolean, onClick: () -> Unit) = IconToggleButton(
    on, { onClick() }, colors = IconButtonDefaults.iconToggleButtonColors(
        contentColor = LocalContentColor.current.copy(alpha = .7f),
        checkedContainerColor = MaterialTheme.colorScheme.secondaryContainer, checkedContentColor = MaterialTheme.colorScheme.onSecondaryContainer,
    ),
) { Icon(painterResource(icon), stringResource(label), Modifier.size(20.dp)) }

/** Where the Mac's song is, to drag, with the time gone and the time left under it, and [between] below them. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun SeekBar(
    track: Protocol.MacTrack, place: Protocol.MacTrack.Place, onSeek: (Double) -> Unit, modifier: Modifier = Modifier,
    between: @Composable () -> Unit = {},
) {
    val bar = remember(place.dur) { SliderState((track.position() ?: 0.0).toFloat(), trackRange = 0f..place.dur.toFloat()) }
    var dragging by remember { mutableStateOf(false) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    // Once a second, as each new second begins, and only while someone can see it.
    LaunchedEffect(track, dragging) {
        if (!dragging) lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            do {
                val now = track.position() ?: 0.0
                bar.value = now.toFloat()
                delay(1_000 - (now * 1_000).toLong() % 1_000)
            } while (track.playing && now < place.dur)
        }
    }
    val gone = minutes(bar.value.toLong())
    val label = stringResource(R.string.control_seek)
    val state = stringResource(R.string.control_seek_state, gone, minutes(place.dur.toLong()))
    val touch = remember { MutableInteractionSource() }
    Column(modifier) {
        Slider(
            state = bar,
            onValueChange = { dragging = true; bar.value = it },
            onValueChangeFinished = { onSeek(bar.value.toDouble()); dragging = false },
            modifier = Modifier.semantics { contentDescription = label; stateDescription = state },
            interactionSource = touch,
            thumb = { SliderDefaults.Thumb(touch, thumbSize = DpSize(4.dp, 20.dp)) },
            track = { SliderDefaults.Track(it, Modifier.height(4.dp), drawStopIndicator = null) },
        )
        Row(Modifier.fillMaxWidth()) {
            Time(gone, Modifier.weight(1f), TextAlign.Start)
            Time("−" + minutes(place.dur.toLong() - bar.value.toLong()), Modifier.weight(1f), TextAlign.End)
        }
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { between() }
    }
}

/** 3:08, as players write it. */
private fun minutes(seconds: Long) = DateUtils.formatElapsedTime(seconds).removePrefix("0")

@Composable
private fun Time(text: String, modifier: Modifier, align: TextAlign) =
    Text(
        text, modifier, textAlign = align, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1,
        // Beside the buttons there is no room for the largest text.
        autoSize = TextAutoSize.StepBased(minFontSize = 8.sp, maxFontSize = MaterialTheme.typography.labelMedium.fontSize),
    )

/** After a press the Mac cannot follow yet: macOS asks there. */
@Composable
internal fun AllowOnMac(modifier: Modifier = Modifier) = Text(
    stringResource(R.string.control_allow_on_mac), modifier.fillMaxWidth().semantics { liveRegion = LiveRegionMode.Polite },
    style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.primary, textAlign = TextAlign.Center,
)

/**
 * The cover's own colours, melted into each other. Blurred once while it is only [BLUR] dots wide, so it costs
 * nothing while it is shown and stays smooth when it is drawn as large as the card.
 */
private fun Bitmap.melted(): Bitmap {
    val soft = Bitmap.createScaledBitmap(this, BLUR, BLUR, true)
    val dots = IntArray(BLUR * BLUR)
    soft.getPixels(dots, 0, BLUR, 0, 0, BLUR, BLUR)
    // Three passes of a box each way come close to a Gaussian.
    repeat(3) { boxBlur(dots, 1, BLUR); boxBlur(dots, BLUR, 1) }
    return Bitmap.createBitmap(dots, BLUR, BLUR, Bitmap.Config.ARGB_8888)
}

/** Averages each dot with its neighbours [step] apart; [line] leads from one line to the next. The edges repeat. */
private fun boxBlur(dots: IntArray, step: Int, line: Int) {
    val row = IntArray(BLUR)
    for (y in 0 until BLUR) {
        for (x in 0 until BLUR) row[x] = dots[y * line + x * step]
        for (x in 0 until BLUR) {
            var r = 0; var g = 0; var b = 0
            for (i in x - REACH..x + REACH) {
                val c = row[i.coerceIn(0, BLUR - 1)]
                r += c shr 16 and 0xFF; g += c shr 8 and 0xFF; b += c and 0xFF
            }
            val n = 2 * REACH + 1
            dots[y * line + x * step] = 0xFF shl 24 or (r / n shl 16) or (g / n shl 8) or b / n
        }
    }
}

private const val BLUR = 48
private const val REACH = 6
