// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.setup

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.widget.ImageView
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import dev.andromac.BuildConfig
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.SharedSetting
import dev.andromac.core.Store
import dev.andromac.feature.CallBridge
import dev.andromac.feature.SettingsSync
import dev.andromac.feature.SmsBridge
import dev.andromac.feature.Updater
import dev.andromac.ui.HomeActivity
import dev.andromac.ui.components.Feature
import dev.andromac.ui.components.FeatureTour
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.Scene
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.components.Way
import dev.andromac.ui.settings.HelpActivity
import dev.andromac.ui.settings.autoInstallUpdates
import dev.andromac.ui.theme.AndroMacSize
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.setAndroMacContent

/**
 * The setup flow: a welcome, the permissions in their three groups, then the connection guide.
 * It opens by itself once, on the first launch of an unpaired phone, and again from Settings.
 *
 * Every step can be passed over with Next, and Skip leaves the whole flow; the main screen's
 * permission card and Settings, Permissions catch whatever was left. A step whose permissions are
 * all granted is passed over, and one the user completes moves on by itself. Allow asks for a
 * step's permissions one after another. Nothing here runs on a timer: the states are re-read when
 * the user comes back from a dialog or a settings screen.
 */
class OnboardingActivity : ComponentActivity() {

    /** [bodyRes] 0: the step has no line under its title. */
    private enum class Step(val titleRes: Int, val bodyRes: Int, val kind: Permission.Kind? = null) {
        WELCOME(R.string.onboarding_welcome_title, R.string.onboarding_welcome_body),
        REQUIRED(R.string.onboarding_required_title, R.string.onboarding_required_body, Permission.Kind.REQUIRED),
        RECOMMENDED(R.string.onboarding_recommended_title, R.string.onboarding_recommended_body, Permission.Kind.RECOMMENDED),
        OPTIONAL(R.string.onboarding_optional_title, R.string.onboarding_optional_body, Permission.Kind.OPTIONAL),
        CHOICES(R.string.onboarding_choices_title, R.string.onboarding_choices_body),
        // The guide below the title says the rest.
        CONNECT(R.string.onboarding_connect_title, 0);

        // Local network access is requested at Pair, where Android 17 shows its device picker, and codes need
        // a Mac already paired over Bluetooth, which nobody has here.
        val permissions = kind?.let { Permission.current(it) - setOf(Permission.LOCAL_NETWORK, Permission.CODES) }.orEmpty()
    }

    private lateinit var store: Store
    private lateinit var steps: List<Step>
    private var index by mutableIntStateOf(0)
    private val step get() = steps[index]
    /** Changes whenever permission states may have, so the screen reads them again. */
    private var tick by mutableIntStateOf(0)
    private var guide by mutableStateOf(GuideState(false, "", false, "", ""))

    /** One delayed step forward after the last grant, so the check is seen before the page turns. */
    private val handler = Handler(Looper.getMainLooper())
    private val advance = Runnable { next() }
    /** Whether the step was complete when last drawn: only a change since then moves on by itself. */
    private var wasComplete = false

    /** What Allow has asked for, each once; the rows ask again. */
    private val asked = mutableSetOf<Permission>()
    /** The one Allow is asking for now, and whether its Android dialog was answered. */
    private var asking: Permission? = null
    private var answered = false
    private val askOn = Runnable { askNext() }

    /** A pairing request belongs on the main screen, which confirms the code. */
    private val listener: (Link.State) -> Unit = { s ->
        runOnUiThread {
            if (s is Link.State.NeedsPairing) openMain(pair = false)
            else if (step == Step.CONNECT) guide = guideState()
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        // Seen once is enough: it never opens on its own again, however it is left.
        store.onboardingDone = true
        store.whatsNewSeen = WhatsNewActivity.VERSION
        // A paired phone has nothing to connect; its flow ends with the permissions.
        steps = Step.entries.filter { it != Step.CONNECT || !store.isPaired }
        index = savedInstanceState?.getInt(KEY_STEP)?.coerceIn(steps.indices) ?: 0
        wasComplete = isComplete(step)
        guide = guideState()

        setAndroMacContent {
            BackHandler(enabled = index > 0) { previous() }
            val pager = rememberPagerState { steps.size }
            LaunchedEffect(index) { pager.animateScrollToPage(index) }
            val label = tick.let {
                when {
                    step == Step.WELCOME -> R.string.onboarding_start
                    step == Step.CONNECT -> R.string.pair
                    toAsk().isNotEmpty() -> if (step == Step.OPTIONAL) R.string.onboarding_ask_each else R.string.permission_allow
                    // Steps already complete are passed over, so this may be the last one shown.
                    (index + 1 until steps.size).all { isComplete(steps[it]) } -> R.string.onboarding_done
                    else -> R.string.onboarding_next
                }
            }
            Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surface) {
                Column(Modifier.safeDrawingPadding().wrapContentWidth().widthIn(max = 640.dp).fillMaxWidth()) {
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = AndroMacSpacing.screen),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Progress(index, steps.size, Modifier.weight(1f))
                        TextButton(onClick = ::finish) { Text(stringResource(R.string.onboarding_skip)) }
                    }
                    HorizontalPager(pager, Modifier.weight(1f), userScrollEnabled = false, beyondViewportPageCount = 0) { page ->
                        StepPage(steps[page])
                    }
                    Row(
                        Modifier.fillMaxWidth().padding(start = AndroMacSpacing.l, end = AndroMacSpacing.l, top = AndroMacSpacing.s, bottom = AndroMacSpacing.l),
                        horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.s),
                    ) {
                        val height = Modifier.heightIn(min = AndroMacSize.bottomAction)
                        val asks = label == R.string.permission_allow || label == R.string.onboarding_ask_each
                        if (asks) {
                            TextButton(onClick = ::next, height) { Text(stringResource(R.string.onboarding_not_now)) }
                        }
                        Button(
                            onClick = {
                                when {
                                    asks -> askNext()
                                    label == R.string.pair -> openMain(pair = true)
                                    else -> next()
                                }
                            },
                            modifier = height.weight(1f),
                        ) { Text(stringResource(label)) }
                    }
                }
            }
        }
    }

    @androidx.compose.runtime.Composable
    private fun StepPage(s: Step) {
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AndroMacSpacing.l, vertical = AndroMacSpacing.xl)
                .semantics { paneTitle = getString(s.titleRes) },
            horizontalAlignment = Alignment.CenterHorizontally,
            // The titles stay in one place as the pages turn; the welcome stands in the middle.
            verticalArrangement = if (s == Step.WELCOME) Arrangement.Center else Arrangement.Top,
        ) {
            if (s == Step.WELCOME) {
                // The app's own icon, masked to the launcher's shape (an adaptive icon has no Compose painter).
                AndroidView(
                    factory = { ImageView(it).apply { setImageResource(R.mipmap.ic_launcher) } },
                    modifier = Modifier.padding(bottom = AndroMacSpacing.l).size(AndroMacSize.mark),
                )
            }
            Text(
                stringResource(s.titleRes), color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.headlineMedium, textAlign = TextAlign.Center,
                modifier = Modifier.semantics { heading() },
            )
            if (s.bodyRes != 0) {
                Text(
                    stringResource(s.bodyRes), style = MaterialTheme.typography.bodyLarge,
                    color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center,
                    modifier = Modifier.padding(top = AndroMacSpacing.s),
                )
            }
            if (s == Step.WELCOME) {
                Box(Modifier.padding(top = AndroMacSpacing.xl)) {
                    FeatureTour(listOf(
                        Feature(R.drawable.ic_bell, R.string.onboarding_feature_notifications, R.string.onboarding_feature_notifications_body, Scene.BANNER),
                        Feature(R.drawable.ic_clipboard, R.string.onboarding_feature_clipboard, R.string.onboarding_feature_clipboard_body, way = Way.BOTH),
                        Feature(R.drawable.ic_call, R.string.onboarding_feature_calls, R.string.onboarding_feature_calls_body, Scene.CALL),
                    ))
                }
            }
            if (s.kind != null) {
                Box(Modifier.padding(top = AndroMacSpacing.xl)) { GroupCard { permissionRows(s.permissions, tick) } }
            }
            if (s == Step.CHOICES) {
                Box(Modifier.padding(top = AndroMacSpacing.xl)) { Choices() }
            }
            if (s == Step.CONNECT) {
                Box(Modifier.padding(top = AndroMacSpacing.xl)) {
                    ConnectionGuide(guide, onHelp = { startActivity(Intent(this@OnboardingActivity, HelpActivity::class.java)) }, showHeader = false)
                }
            }
        }
    }

    /** What people have to decide for themselves; everything else has a default that suits most. */
    @androidx.compose.runtime.Composable
    private fun Choices() {
        var remote by remember { mutableStateOf(store.shared(SharedSetting.REMOTE).on) }
        var locked by remember { mutableStateOf(store.onlyWhenLocked) }
        var updates by remember { mutableStateOf(autoInstallUpdates) }
        GroupCard {
            // The first Mac takes it over when it pairs. With several, each has its own switch.
            if (store.savedMacs.size < 2) item {
                SwitchRow(
                    stringResource(R.string.away_remote), remote, { remote = it; SettingsSync.set(store, SharedSetting.REMOTE, it) },
                    subtitle = stringResource(R.string.away_remote_ask), icon = R.drawable.ic_away,
                )
            }
            item {
                SwitchRow(
                    stringResource(R.string.only_when_locked), locked, { locked = it; store.onlyWhenLocked = it },
                    subtitle = stringResource(R.string.onboarding_choices_locked), icon = R.drawable.ic_bell,
                )
            }
            // Below Android 12 an app cannot update itself without asking.
            if (!BuildConfig.FROM_PLAY && Build.VERSION.SDK_INT >= 31) item {
                SwitchRow(
                    stringResource(R.string.update_auto), updates, { updates = it; autoInstallUpdates = it },
                    subtitle = if (Updater.canInstall(this@OnboardingActivity)) null else stringResource(R.string.update_auto_ask), icon = R.drawable.ic_update,
                )
            }
        }
    }

    /** One segment per step: done and current in primary, the rest outlined. */
    @androidx.compose.runtime.Composable
    private fun Progress(current: Int, count: Int, modifier: Modifier) {
        val description = stringResource(R.string.onboarding_progress, current + 1, count)
        Row(modifier.semantics { contentDescription = description }, horizontalArrangement = Arrangement.spacedBy(AndroMacSpacing.xs)) {
            for (i in 0 until count) {
                val color by androidx.compose.animation.animateColorAsState(
                    if (i <= current) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant,
                    MaterialTheme.motionScheme.defaultEffectsSpec(), label = "segment",
                )
                Box(Modifier.weight(1f).height(AndroMacSpacing.xs).clip(CircleShape).background(color))
            }
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putInt(KEY_STEP, index)
    }

    override fun onStart() {
        super.onStart()
        Link.addListener(listener)
    }

    /** Back from a dialog or a settings screen: re-read the states, and move on if this finished the step. */
    override fun onResume() {
        super.onResume()
        tick++
        CallBridge.settingChanged()
        SmsBridge.settingChanged()
        if (step == Step.CONNECT) guide = guideState()
        val complete = isComplete(step)
        val last = asking
        asking = null
        if (complete && !wasComplete) handler.postDelayed(advance, ADVANCE_DELAY_MS)
        // Back from a settings screen with nothing turned on: the user wants to stop here.
        else if (last != null && (answered || last.granted(this))) handler.postDelayed(askOn, ADVANCE_DELAY_MS)
        answered = false
        wasComplete = complete
        if (explainGreyedOut()) asked -= Permission.NOTIFICATION_ACCESS
    }

    override fun onPause() {
        handler.removeCallbacks(advance)
        handler.removeCallbacks(askOn)
        super.onPause()
    }

    override fun onStop() {
        Link.removeListener(listener)
        super.onStop()
    }

    @Deprecated("Deprecated in Java")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        @Suppress("DEPRECATION")
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        onPermissionsResult(permissions, grantResults)
        answered = true
        tick++
    }

    // ---------------------------------------------------------------- steps

    /** A permission step with nothing left to grant. The others are never complete on their own. */
    private fun isComplete(s: Step): Boolean =
        s.kind != null && s.permissions.all { it.granted(this) }

    private fun toAsk(): List<Permission> = step.permissions.filter { it !in asked && !it.granted(this) }

    /** One at a time, so each comes with its own explanation where Google Play wants one. */
    private fun askNext() {
        asking = toAsk().firstOrNull()?.also { asked += it; grant(it) }
        tick++
    }

    private fun next() {
        handler.removeCallbacks(advance)
        handler.removeCallbacks(askOn)
        asking = null
        var i = index + 1
        while (i < steps.size && isComplete(steps[i])) i++
        if (i < steps.size) show(i) else finish()
    }

    private fun previous() {
        var i = index - 1
        while (i > 0 && isComplete(steps[i])) i--
        show(i.coerceAtLeast(0))
    }

    private fun show(i: Int) {
        index = i
        if (step == Step.CONNECT) guide = guideState()
        wasComplete = isComplete(step)
        tick++
    }

    /** Back to the main screen, under which this flow usually runs; [pair] opens the Mac picker there. */
    private fun openMain(pair: Boolean) {
        startActivity(
            Intent(this, HomeActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra(HomeActivity.EXTRA_PAIR, pair)
        )
        finish()
    }

    private companion object {
        const val KEY_STEP = "step"
        const val ADVANCE_DELAY_MS = 600L
    }
}
