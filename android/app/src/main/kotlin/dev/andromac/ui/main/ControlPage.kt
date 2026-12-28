// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.main

import android.content.Intent
import android.content.res.Configuration
import android.view.HapticFeedbackConstants
import androidx.activity.ComponentActivity
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.SliderState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.Store
import dev.andromac.core.TouchPad
import dev.andromac.core.inParts
import dev.andromac.core.typed
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.LocalTabBarRoom
import dev.andromac.ui.components.TileAction
import dev.andromac.ui.components.TilePair
import dev.andromac.ui.theme.AndroMacSpacing
import java.text.NumberFormat
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import org.json.JSONObject

/**
 * The Mac from the phone: a trackpad with a keyboard, the volume and the display. What plays there is
 * on the home screen, and only there. The Mac reports its volume only while this page is open, and decides what of this it takes.
 */
internal class ControlPage(activity: ComponentActivity, private val onPair: () -> Unit) : Page(activity) {

    private var mac by mutableStateOf<Protocol.MacSystem?>(null)
    private var name by mutableStateOf("")
    private var watching = false
    private var connected by mutableStateOf(false)
    private var dialling by mutableStateOf(false)
    private var tooOld by mutableStateOf(false)
    private var status by mutableIntStateOf(R.string.state_waiting_mac)
    private val listener: (Link.State) -> Unit = { activity.runOnUiThread { linkChanged() } }

    private fun send(cmd: String, fill: JSONObject.() -> Unit = {}) {
        Link.send(Protocol.macControl(cmd).apply(fill))
    }

    private val pad = TouchPad(object : TouchPad.Out {
        override fun move(dx: Float, dy: Float) = send("move") { put("x", tenths(dx)); put("y", tenths(dy)) }
        override fun scroll(dx: Float, dy: Float) = send("scroll") { put("x", tenths(dx)); put("y", tenths(dy)) }
        override fun click(right: Boolean) { tick(); send("click") { put("right", right) } }
        override fun hold(down: Boolean) { tick(if (down) HapticFeedbackConstants.LONG_PRESS else HapticFeedbackConstants.KEYBOARD_TAP); send("hold") { put("down", down) } }
        private fun tenths(value: Float) = (value * 10).roundToInt() / 10.0
    })

    /**
     * What a press leads to shows at once, as if the Mac were this phone. Its own report replaces it;
     * a Mac that says nothing did not do it.
     */
    private fun expect(change: Protocol.MacSystem.() -> Protocol.MacSystem) {
        mac = mac?.change()
        activity.window.decorView.removeCallbacks(settle)
        activity.window.decorView.postDelayed(settle, 2_500)
    }

    private val settle = Runnable { mac = reported() }

    private fun reported() = if (watching) Link.macSystem ?: Link.lastSystem else null

    private fun tick(kind: Int = HapticFeedbackConstants.KEYBOARD_TAP) {
        activity.window.decorView.performHapticFeedback(kind)
    }

    /** Asks for the Mac's state once per link: a reconnect starts a new session there. */
    private fun linkChanged() {
        paired = store.isPaired
        val link = Link.state as? Link.State.Connected
        connected = link != null
        dialling = Link.state is Link.State.Searching && !Link.waiting
        status = when {
            Link.state is Link.State.KeyChanged -> R.string.state_key_changed
            dialling -> R.string.state_connecting
            Link.resting -> R.string.state_disconnected
            else -> R.string.state_waiting_mac
        }
        tooOld = Link.macControllable == false
        if (link == null) {
            watching = false
            mac = null
            return
        }
        name = link.peerName
        if (!watching && Link.macControllable == true) {
            watching = true
            Link.watchMac(this, true)
        }
        mac = reported()
    }

    private val store = Store(activity)
    private var paired by mutableStateOf(store.isPaired)

    override fun onShow() {
        Link.addListener(listener)
    }

    override fun onHide() {
        Link.removeListener(listener)
        pad.release()
        Link.watchMac(this, false)       // also after a dropped link, or this page would count as open forever
        watching = false
    }

    @OptIn(ExperimentalMaterial3Api::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
    @Composable
    override fun Content() {
        var typing by rememberSaveable { mutableStateOf(false) }
        val state = mac
        Scaffold(
            containerColor = MaterialTheme.colorScheme.surface,
            contentWindowInsets = WindowInsets.safeDrawing,      // the soft keyboard too
            topBar = {
                TopAppBar(
                    title = { Text(name.ifEmpty { stringResource(R.string.control_title) }, Modifier.semantics { heading() }, maxLines = 1) },
                )
            },
        ) { inner ->
            val corner: @Composable () -> Unit = {
                KeyboardButton { typing = !typing }
                FilledTonalIconButton(onClick = { activity.startActivity(Intent(activity, TrackpadActivity::class.java)) }) {
                    Icon(painterResource(R.drawable.ic_fullscreen), stringResource(R.string.control_full_screen))
                }
            }
            // Typing, the keyboard is where the bar was.
            val room = if (WindowInsets.isImeVisible) PaddingValues(0.dp) else LocalTabBarRoom.current
            Column(
                Modifier.padding(inner).fillMaxSize().padding(horizontal = AndroMacSpacing.screen).padding(room).padding(bottom = AndroMacSpacing.l),
                verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.m),
            ) {
                when {
                    !paired -> Notice(stringResource(R.string.state_unpaired), Modifier.weight(1f), button = R.string.pair, onButton = onPair)
                    !connected -> Notice(
                        stringResource(status), Modifier.weight(1f),
                        button = if (status == R.string.state_key_changed) R.string.key_changed_review else R.string.connection_now,
                        onButton = onPair.takeIf { !dialling },
                    )
                    state == null -> Notice(stringResource(if (tooOld) R.string.version_mismatch_mac else R.string.control_waiting), Modifier.weight(1f))
                    !state.allowed -> Notice(stringResource(R.string.control_off), Modifier.weight(1f), openOnMac = true)
                    // On its side the phone has no height for both: the trackpad beside the controls.
                    LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE ->
                        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.m)) {
                            PadOrNotice(state, Modifier.weight(1.6f).fillMaxHeight(), corner)
                            Column(
                                Modifier.weight(1f).fillMaxHeight().verticalScroll(rememberScrollState()),
                                verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.m, Alignment.CenterVertically),
                            ) { if (typing && state.pointer) Keyboard() else Controls(state) }
                        }
                    !state.pointer -> Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.m)) {
                        Controls(state)
                        PadOrNotice(state, Modifier, corner)
                    }
                    // The trackpad takes what the controls leave; on a small screen or with large text they
                    // scroll before it gets too small to point with.
                    else -> BoxWithConstraints(Modifier.weight(1f)) {
                        val left = (maxHeight - 160.dp - AndroMacSpacing.m).coerceAtLeast(0.dp)
                        Column(verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.m)) {
                            PadOrNotice(state, Modifier.weight(1f), corner)
                            Column(Modifier.heightIn(max = left).verticalScroll(rememberScrollState()), Arrangement.spacedBy(AndroMacSpacing.m)) {
                                if (typing && state.pointer) Keyboard() else Controls(state)
                            }
                        }
                    }
                }
            }
        }
    }

    /** Nothing but the trackpad, from edge to edge, with the keyboard when it is asked for ([TrackpadActivity]). */
    @Composable
    fun Full(onClose: () -> Unit) {
        var typing by rememberSaveable { mutableStateOf(false) }
        val state = mac
        val ready = connected && state?.allowed == true && state.pointer
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surface) {
            Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.ime), verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
                Box(Modifier.weight(1f).fillMaxWidth()) {
                    val exit: @Composable () -> Unit = {
                        FilledTonalIconButton(onClick = onClose) {
                            Icon(painterResource(R.drawable.ic_fullscreen_exit), stringResource(R.string.control_full_screen_exit))
                        }
                    }
                    if (ready) Pad(Modifier.fillMaxSize(), RectangleShape, WindowInsets.displayCutout) {
                        KeyboardButton { typing = !typing }
                        exit()
                    } else {
                        Notice(
                            stringResource(if (connected) R.string.control_waiting else R.string.state_waiting_mac),
                            Modifier.align(Alignment.Center).padding(AndroMacSpacing.screen),
                        )
                        Box(Modifier.align(Alignment.TopEnd).windowInsetsPadding(WindowInsets.displayCutout).padding(AndroMacSpacing.m)) { exit() }
                    }
                }
                if (typing && ready) Column(
                    Modifier.windowInsetsPadding(WindowInsets.displayCutout.only(WindowInsetsSides.Horizontal))
                        .padding(horizontal = AndroMacSpacing.m).padding(bottom = AndroMacSpacing.s),
                    verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.s),
                ) { Keyboard() }
            }
        }
    }

    @Composable
    private fun KeyboardButton(onClick: () -> Unit) = FilledTonalIconButton(onClick = onClick) {
        Icon(painterResource(R.drawable.ic_keyboard), stringResource(R.string.control_keyboard))
    }

    @Composable
    private fun PadOrNotice(state: Protocol.MacSystem, modifier: Modifier, corner: @Composable () -> Unit) {
        if (state.pointer) Pad(modifier, corner = corner)
        else Notice(
            stringResource(if (state.pointerAsk) R.string.control_trackpad_ask else R.string.control_trackpad_off), modifier,
            note = stringResource(if (state.pointerAsk) R.string.control_trackpad_ask_note else R.string.control_trackpad_off_note), openOnMac = true,
        )
    }

    @Composable
    private fun Notice(text: String, modifier: Modifier, note: String? = null, openOnMac: Boolean = false, button: Int = R.string.control_open_mac, onButton: (() -> Unit)? = { send("settings") }.takeIf { openOnMac }) {
        Surface(modifier.fillMaxWidth(), shape = MaterialTheme.shapes.extraLarge, color = MaterialTheme.colorScheme.surfaceContainerLow) {
            Column(
                Modifier.padding(AndroMacSpacing.xl),
                verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.m, Alignment.CenterVertically),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(text, style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center)
                if (note != null) Text(
                    note, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center,
                )
                if (onButton != null) Button(shapes = ButtonDefaults.shapes(), onClick = onButton) { Text(stringResource(button)) }
            }
        }
    }

    /** [corner]: its buttons, at the same place on the page and on the whole screen. */
    @Composable
    private fun Pad(
        modifier: Modifier, shape: Shape = MaterialTheme.shapes.extraLarge, insets: WindowInsets = WindowInsets(0), corner: @Composable () -> Unit,
    ) {
        val label = stringResource(R.string.control_trackpad)
        val view = LocalView.current
        var touched by remember { mutableStateOf(false) }
        // The help is for the first look; whoever has started to point does not need it any more.
        var used by rememberSaveable { mutableStateOf(false) }
        val fingers = remember { mutableStateListOf<Offset>() }
        // A page someone points with is in use, however long the finger rests; one left alone for five minutes is not.
        DisposableEffect(view) { onDispose { view.keepScreenOn = false } }
        LaunchedEffect(touched) {
            view.keepScreenOn = true
            if (!touched) {
                delay(5 * 60_000L)
                view.keepScreenOn = false
            }
        }
        val surface by animateColorAsState(
            MaterialTheme.colorScheme.run { if (touched) surfaceContainerHighest else surfaceContainerHigh },
            MaterialTheme.motionScheme.fastEffectsSpec(), label = "pad",
        )
        val halo = MaterialTheme.colorScheme.primary
        val glow by animateFloatAsState(if (touched) .22f else 0f, MaterialTheme.motionScheme.defaultEffectsSpec(), label = "halo")
        val help by animateFloatAsState(if (used) 0f else 1f, MaterialTheme.motionScheme.defaultEffectsSpec(), label = "help")
        Box(modifier.fillMaxWidth()) {
            Surface(
                // A drag that starts at the pad's edge is a drag, not Android's Back.
                Modifier.fillMaxSize().systemGestureExclusion().semantics { contentDescription = label }.pointerInput(Unit) {
                    awaitEachGesture {
                        val first = awaitFirstDown()
                        first.consume()
                        touched = true
                        used = true
                        fingers.clear()
                        fingers += first.position
                        pad.down(first.uptimeMillis)
                        var last = first.uptimeMillis
                        try {
                            while (true) {
                                val event = awaitPointerEvent()
                                val down = event.changes.filter { it.pressed }
                                last = event.changes.maxOf { it.uptimeMillis }
                                if (down.isEmpty()) break
                                fingers.clear()
                                down.mapTo(fingers) { it.position }
                                val x = down.map { it.positionChange().x }.average().toFloat() / density
                                val y = down.map { it.positionChange().y }.average().toFloat() / density
                                pad.moved(down.size, x, y)
                                event.changes.forEach { it.consume() }
                            }
                            pad.up(last)
                        } finally {
                            touched = false
                            pad.release()
                        }
                    }
                },
                shape = shape, color = surface,
            ) {
                // A soft light under each finger, drawn only, so pointing recomposes nothing.
                Box(Modifier.drawBehind {
                    if (glow > 0f) for (finger in fingers) {
                        drawCircle(Brush.radialGradient(listOf(halo.copy(alpha = glow), Color.Transparent), finger, 72.dp.toPx()), 72.dp.toPx(), finger)
                    }
                }, contentAlignment = Alignment.BottomCenter) {
                    Text(
                        stringResource(R.string.control_trackpad_help), Modifier.padding(AndroMacSpacing.l).graphicsLayer { alpha = help },
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center,
                        // Large text shrinks before the pad cuts it off.
                        autoSize = TextAutoSize.StepBased(minFontSize = 8.sp, maxFontSize = MaterialTheme.typography.bodySmall.fontSize),
                    )
                }
            }
            // Beside the pad's surface, not in it: a tap on a button is no click on the Mac.
            Row(
                Modifier.align(Alignment.TopEnd).windowInsetsPadding(insets).padding(AndroMacSpacing.m),
                horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s),
            ) { corner() }
        }
    }

    @Composable
    private fun Controls(state: Protocol.MacSystem) {
        GroupCard {
            block { Volume(state) }
        }
        if (state.lock) TilePair(
            TileAction(stringResource(R.string.control_display_off), R.drawable.ic_bedtime) { send("display_off") },
            TileAction(stringResource(R.string.control_lock), R.drawable.ic_lock) { send("lock") },
        )
    }

    /** The Mac's own volume, whatever plays there. */
    @OptIn(ExperimentalMaterial3Api::class)
    @Composable
    private fun Volume(state: Protocol.MacSystem) {
        Row(
            Modifier.padding(start = AndroMacSpacing.xs, end = AndroMacSpacing.inCard, top = AndroMacSpacing.xs, bottom = AndroMacSpacing.xs),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.xs),
        ) {
            IconButton(onClick = {
                tick()
                send("mute") { put("on", !state.muted) }
                expect { copy(muted = !state.muted) }
            }) {
                Icon(
                    painterResource(if (state.muted) R.drawable.ic_volume_off else R.drawable.ic_volume),
                    stringResource(if (state.muted) R.string.control_unmute else R.string.control_mute),
                )
            }
            val volume = state.volume
            if (volume == null) Text(stringResource(R.string.control_no_volume), Modifier.padding(vertical = AndroMacSpacing.m), style = MaterialTheme.typography.bodyMedium)
            else {
                // The finger leads while it is down, and a moment longer: the Mac's answers to the values
                // it passed are still on their way, and would pull the thumb back.
                var dragged by remember { mutableStateOf<Float?>(null) }
                var released by remember { mutableStateOf(false) }
                LaunchedEffect(released) {
                    if (!released) return@LaunchedEffect
                    delay(500)
                    dragged = null
                    released = false
                }
                val label = stringResource(R.string.control_volume)
                val shown by animateFloatAsState(volume.toFloat(), MaterialTheme.motionScheme.defaultEffectsSpec(), label = "volume")
                val percent = remember(LocalConfiguration.current) { NumberFormat.getPercentInstance() }
                val touch = remember { MutableInteractionSource() }
                val bar = remember { SliderState(volume.toFloat(), trackRange = 0f..100f) }
                bar.value = dragged ?: shown
                Slider(
                    state = bar,
                    onValueChange = { value ->
                        if (value.roundToInt() != (dragged ?: volume.toFloat()).roundToInt()) send("volume") { put("value", value.roundToInt()) }
                        dragged = value
                        released = false
                    },
                    onValueChangeFinished = {
                        dragged?.let { expect { copy(volume = it.roundToInt()) } }
                        released = true
                    },
                    modifier = Modifier.weight(1f).semantics { contentDescription = label },
                    interactionSource = touch,
                    thumb = { SliderDefaults.Thumb(touch, thumbSize = DpSize(4.dp, 28.dp)) },
                    track = { SliderDefaults.Track(it, Modifier.height(12.dp), drawStopIndicator = null) },
                )
                Text(
                    if (state.muted) stringResource(R.string.control_muted) else percent.format((dragged ?: volume.toFloat()).roundToInt() / 100.0),
                    Modifier.widthIn(min = 48.dp).clearAndSetSemantics {}, textAlign = TextAlign.End,
                    style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }

    /** What is typed goes over as it changes. Kept in memory only, and gone with Return. */
    @Composable
    private fun Keyboard() {
        var text by remember { mutableStateOf("") }
        val focus = remember { FocusRequester() }
        LaunchedEffect(Unit) { focus.requestFocus() }
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s)) {
            for ((key, label) in listOf(
                "escape" to "esc", "tab" to "tab", "left" to "←", "up" to "↑", "down" to "↓", "right" to "→",
                "delete" to stringResource(R.string.control_delete),
            )) FilledTonalButton(shapes = ButtonDefaults.shapes(), onClick = {
                send("key") { put("key", key) }
                text = ""       // the Mac's text and this field no longer match, as after Return
            }) { Text(label) }
        }
        OutlinedTextField(
            value = text,
            onValueChange = { new ->
                for ((delete, add) in inParts(typed(text, new))) send("type") { put("delete", delete); put("text", add) }
                text = new
            },
            placeholder = { Text(stringResource(R.string.control_type)) },
            keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Send),
            keyboardActions = KeyboardActions(onSend = { send("key") { put("key", "return") }; text = "" }),
            maxLines = 3,
            modifier = Modifier.fillMaxWidth().focusRequester(focus),
        )
    }
}
