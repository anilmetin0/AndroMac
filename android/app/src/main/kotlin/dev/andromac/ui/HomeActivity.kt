// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui

import android.app.Activity
import android.content.Intent
import android.net.ConnectivityManager
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.RequiresApi
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.VisibilityThreshold
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import dev.andromac.BuildConfig
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.SharedSetting
import dev.andromac.core.Store
import dev.andromac.core.Version
import dev.andromac.feature.ClipboardBridge
import dev.andromac.feature.FindPhone
import dev.andromac.feature.MacWidget
import dev.andromac.feature.SettingsSync
import dev.andromac.feature.UpdateCheck
import dev.andromac.feature.Updater
import dev.andromac.net.LinkService
import dev.andromac.ui.components.CardState
import dev.andromac.ui.components.LocalTabBarRoom
import dev.andromac.ui.components.TAB_BAR_ROOM
import dev.andromac.ui.components.Tab
import dev.andromac.ui.components.TabBar
import dev.andromac.ui.components.behindTabBar
import dev.andromac.ui.main.ClipboardPage
import dev.andromac.ui.main.ControlPage
import dev.andromac.ui.main.MainActions
import dev.andromac.ui.main.MainScreen
import dev.andromac.ui.main.MainUiState
import dev.andromac.ui.main.PairingSheet
import dev.andromac.ui.main.PairingUi
import dev.andromac.ui.main.UpdateOfferDialog
import dev.andromac.ui.settings.ChangesActivity
import dev.andromac.ui.settings.FileSettingsActivity
import dev.andromac.ui.settings.HelpActivity
import dev.andromac.ui.settings.SettingsPage
import dev.andromac.ui.settings.UpdateSettingsActivity
import dev.andromac.ui.settings.ago
import dev.andromac.ui.settings.currentVersion
import dev.andromac.ui.settings.fakeUpdateIfAsked
import dev.andromac.ui.settings.newerRelease
import dev.andromac.ui.settings.offerOrInstallUpdate
import dev.andromac.ui.settings.openReleasePage
import dev.andromac.ui.settings.releaseNotes
import dev.andromac.ui.settings.runUpdateCheckIfDue
import dev.andromac.ui.settings.startUpdateInstall
import dev.andromac.ui.settings.updateCardBody
import dev.andromac.ui.settings.updatedTo
import dev.andromac.ui.setup.ConnectionActivity
import dev.andromac.ui.setup.explainGreyedOut
import dev.andromac.ui.setup.KEY_PICKING
import dev.andromac.ui.setup.MacPickerDialog
import dev.andromac.ui.setup.MacSearch
import dev.andromac.ui.setup.OnboardingActivity
import dev.andromac.ui.setup.Permission
import dev.andromac.ui.setup.WhatsNewActivity
import dev.andromac.ui.setup.grant
import dev.andromac.ui.setup.guideState
import dev.andromac.ui.setup.hasVpn
import dev.andromac.ui.setup.lanIpv4
import dev.andromac.ui.setup.needsLocalNetwork
import dev.andromac.ui.setup.onPermissionsResult
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.setAndroMacContent
import java.time.Instant
import java.time.temporal.ChronoUnit
import org.json.JSONObject

/**
 * The home screen.
 *
 * Design rule: the screen shows state, not prose. Status on top (with the Mac's name), the
 * required permissions only while one is missing, the connection guide only while unpaired, what the
 * Mac plays, sending, and the two switches people do reach for. The bar leads to the Mac's controls,
 * the clipboard history and Settings; the guide and diagnostics stay behind the info icon once paired.
 */
class HomeActivity : ComponentActivity() {

    private lateinit var store: Store

    private val listener: (Link.State) -> Unit = { state -> runOnUiThread { render(state) } }
    /** The update card follows the install's progress; Updater calls this on the main thread. */
    private val installChanged: (UpdateCheck.Step) -> Unit = { render(Link.state) }

    /** What the screen draws; [render] rebuilds it. */
    private var ui by mutableStateOf<MainUiState?>(null)
    private var dialog by mutableStateOf<MainDialog?>(null)
    private var search by mutableStateOf<MacSearch?>(null)
    private var watchingMac = false
    private var moved by mutableStateOf<Link.Moved?>(null)

    /** The place the bar has selected; the ones besides the home screen are made as the app opens and drawn when first shown. */
    private var tab by mutableIntStateOf(HOME)
    private val pages by lazy {
        mapOf(CONTROL to ControlPage(this) { if (!store.isPaired) go(HOME); onPairTapped() }, CLIPBOARD to ClipboardPage(this), SETTINGS to SettingsPage(this))
    }
    private var started = false

    /** Copied texts stay out of the picture Android keeps for the recent apps. */
    private fun hidePictureOfTexts() {
        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(tab != CLIPBOARD)
    }

    private fun go(to: Int) {
        if (to == tab) return
        if (started) pages[tab]?.onHide()
        tab = to
        hidePictureOfTexts()
        if (started) { pages[tab]?.onShow(); render(Link.state) }
    }

    private sealed interface MainDialog {
        class Pairing(val peer: String, val sas: String, val key: ByteArray, val hybrid: Boolean, val shape: Protocol.MacShape) : MainDialog
        class KeyChanged(val peer: String, val sas: String) : MainDialog
        class Update(val release: UpdateCheck.Release) : MainDialog
    }

    @OptIn(androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Recents and a restored screen bring back an intent that was answered long ago.
        if (intent.action == ACTION_PICK_FILES &&
            (savedInstanceState != null || intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0)
        ) intent.action = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) finishSplash()
        store = Store(this)
        tab = savedInstanceState?.getInt(KEY_TAB) ?: intent.place()
        hidePictureOfTexts()
        fakeUpdateIfAsked()
        MacWidget.setPreviews(this, store)
        onSharedChange(store) { render(Link.state) }
        // onResume builds the first state before the first frame.
        setAndroMacContent {
            val places = rememberSaveableStateHolder()
            val behind = rememberGraphicsLayer()
            val window = LocalWindowInfo.current.containerDpSize
            val upright = window.width > window.height || window.width >= 600.dp
            BackHandler(tab != HOME) { go(HOME) }
            Box(Modifier.fillMaxSize()) {
                CompositionLocalProvider(LocalTabBarRoom provides if (upright) PaddingValues(start = TAB_BAR_ROOM + AndroMacSpacing.l) else PaddingValues(bottom = TAB_BAR_ROOM)) {
                    AnimatedContent(
                        tab, Modifier.behindTabBar(behind),
                        transitionSpec = {
                            // Both pages move the way the pill does, the old one out as the new one comes in.
                            val way = if (targetState > initialState) 1 else -1
                            val glide = spring(dampingRatio = 1f, stiffness = 700f, visibilityThreshold = IntOffset.VisibilityThreshold)
                            val enter = if (upright) slideInVertically(glide) { way * it / 16 } else slideInHorizontally(glide) { way * it / 8 }
                            val exit = if (upright) slideOutVertically(glide) { -way * it / 16 } else slideOutHorizontally(glide) { -way * it / 8 }
                            enter + fadeIn(spring(1f, 700f)) togetherWith exit + fadeOut(spring(1f, 1400f)) using null
                        }, label = "tab",
                    ) { shown ->
                        places.SaveableStateProvider(shown) {
                            if (shown == HOME) ui?.let { MainScreen(it, actions) { moved } } else pages.getValue(shown).Content()
                        }
                    }
                }
                if (!WindowInsets.isImeVisible) TabBar(
                    TABS, tab, ::go, behind, upright,
                    Modifier.align(if (upright) Alignment.CenterStart else Alignment.BottomCenter).safeDrawingPadding()
                        // Beside the page it keeps clear of the title: a phone held sideways is not much taller than the bar.
                        .then(if (upright) Modifier.padding(start = AndroMacSpacing.l, top = 64.dp) else Modifier.padding(AndroMacSpacing.l, AndroMacSpacing.s)),
                )
            }
            when (val d = dialog) {
                is MainDialog.Pairing -> PairingSheet(
                    pairingUi(getString(R.string.pairing_title, d.peer), false, d.peer, d.sas, pairingNote(d.peer), getString(R.string.pair), getString(R.string.pairing_reject), cancelable = false, shape = d.shape),
                    onConfirm = {
                        dialog = null
                        store.pair(d.key, d.peer, d.hybrid, d.shape)
                        LinkService.start(this, LinkService.ACTION_SWITCH)
                    },
                    onDismiss = {
                        dialog = null
                        LinkService.start(this)      // wakes the worker, which returns to the Mac in use before
                    },
                    onBack = {},
                )
                is MainDialog.KeyChanged -> PairingSheet(
                    pairingUi(getString(R.string.key_changed_title), true, d.peer, d.sas, getString(R.string.key_changed_body, d.peer), getString(R.string.key_changed_reset), getString(android.R.string.cancel), cancelable = true, shape = store.macShape),
                    onConfirm = {
                        dialog = null
                        // The old entry stays: it may be another Mac of the same name.
                        openPicker()
                    },
                    onDismiss = { dialog = null },
                    onBack = { dialog = null },
                )
                is MainDialog.Update -> UpdateOfferDialog(
                    version = getString(R.string.update_dialog_version, d.release.label),
                    notes = if (d.release.apk == null) androidx.compose.ui.text.AnnotatedString(getString(R.string.update_available_page))
                        else releaseNotes(d.release).ifEmpty { androidx.compose.ui.text.AnnotatedString(getString(R.string.update_available_body)) },
                    hasApk = d.release.apk != null,
                    onInstall = {
                        dialog = null
                        if (d.release.apk == null) openReleasePage(d.release.url) else startUpdateInstall()
                    },
                    onLater = { dialog = null },
                    onSkip = { store.updateSkipped = d.release.label; dialog = null },
                )
                null -> Unit
            }
            search?.let { s -> MacPickerDialog(s, onDismiss = { s.close(); search = null }) }
        }

        // The setup flow asks for the permissions, once, on the first launch. A phone paired
        // before the flow existed has been through that already.
        if (!store.onboardingDone && store.isPaired) store.onboardingDone = true
        if (savedInstanceState == null) {
            if (!store.onboardingDone) open(OnboardingActivity::class.java)
            else if (store.whatsNewSeen != WhatsNewActivity.VERSION) open(WhatsNewActivity::class.java)
        }
        // Local network access is not asked for here: on Android 17 its dialog is a device picker,
        // which only makes sense once the user asks to pair or connect (needsLocalNetwork).
        pairRequested = intent.getBooleanExtra(EXTRA_PAIR, false) || savedInstanceState?.getBoolean(KEY_PICKING) == true
        if (savedInstanceState?.getBoolean(EXTRA_REVIEW) == true) intent.putExtra(EXTRA_REVIEW, true)
        // Any start ends the wait for an answer to the pairing code, and a rotation is no answer.
        // Closed and opened again: that ends a Disconnect, as it does on the Mac.
        val again = savedInstanceState == null && Link.resting && store.autoConnect
        if (Link.state !is Link.State.NeedsPairing) LinkService.start(this, if (again) LinkService.ACTION_RESUME else null)
    }

    /** The icon gets the few tenths of a second it still needs, then gives way to the app, which is drawn by then. */
    @RequiresApi(Build.VERSION_CODES.S)
    private fun finishSplash() = splashScreen.setOnExitAnimationListener { splash ->
        val start = splash.iconAnimationStart
        val left = if (start == null) 0
            else ((splash.iconAnimationDuration?.toMillis() ?: 0) - start.until(Instant.now(), ChronoUnit.MILLIS)).coerceIn(0, 600)
        splash.iconView?.animate()?.alpha(0f)?.scaleX(0.85f)?.scaleY(0.85f)?.setDuration(110)?.setStartDelay(left)
        splash.animate().alpha(0f).setDuration(200).setStartDelay(left + 50).withEndAction(splash::remove)
    }

    private val actions by lazy {
        MainActions(
            onHelp = { open(HelpActivity::class.java) },
            // Connected, the card opens the Macs (switch, forget); not connected, a tap connects,
            // like Connect now there. The Macs stay one step away under Settings → Connection.
            onCardClick = {
                when {
                    !hasMacs() -> Unit
                    Link.state is Link.State.KeyChanged -> onPairTapped()
                    // The one in use was forgotten: which of the others is chosen there.
                    Link.state is Link.State.Connected || !store.isPaired -> open(ConnectionActivity::class.java)
                    needsLocalNetwork() -> Unit
                    else -> LinkService.start(this, LinkService.ACTION_CONNECT)
                }
            },
            onPrimary = ::onPairTapped,
            onGrant = ::grant,
            onDismissPermissions = {
                // Dismissal is remembered against what is missing right now, so the card stays gone
                // for this problem and comes back if a different permission is revoked later.
                store.permissionsDismissed = Permission.missingRequired(this).joinToString(",") { it.name }
                render(Link.state)
            },
            onUpdate = { open(UpdateSettingsActivity::class.java) },
            onChanges = { open(ChangesActivity::class.java) },
            onVersionMismatch = {
                val mac = Link.macVersion
                if (mac != null && macIsOlder(mac)) {
                    Link.send(JSONObject().put("t", Protocol.T_UPDATE_NOW))
                    Toast.makeText(this, R.string.version_mismatch_sent, Toast.LENGTH_SHORT).show()
                } else open(UpdateSettingsActivity::class.java)
            },
            onNotifications = {
                SettingsSync.set(store, SharedSetting.NOTIFICATIONS, it)
                if (it) grant(Permission.NOTIFICATION_ACCESS)
                render(Link.state)
            },
            onClipboard = { SettingsSync.set(store, SharedSetting.CLIPBOARD, it) },
            onPlayer = { key ->
                Link.send(Protocol.macControl("media").put("key", key))
                // The press shows at once; the Mac's own report replaces it.
                if (ui?.canPlay == true) ui = ui?.copy(track = ui?.track?.pressed(key))
                settleSoon()
            },
            onSeek = { to ->
                Link.send(Protocol.macControl("seek").put("to", to))
                ui = ui?.copy(track = ui?.track?.movedTo(to))
                settleSoon()
            },
            onSendClip = ::sendClipboard,
            onSendFiles = ::pick,
        )
    }

    /** A Mac that says nothing did not do what was pressed. */
    private fun settleSoon() {
        window.decorView.removeCallbacks(settle)
        window.decorView.postDelayed(settle, 2_500)
    }
    private val settle = Runnable { if (started) render(Link.state) }

    /** The setup flow's last step comes back here to pick the Mac. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        pairRequested = intent.getBooleanExtra(EXTRA_PAIR, false)
        go(intent.place())
    }

    override fun onStart() {
        super.onStart()
        started = true
        Link.addListener(listener)
        Link.onMoved = { runOnUiThread { moved = it } }
        pages[tab]?.onShow()
        Updater.addListener(installChanged)
    }

    @Deprecated("Deprecated in Java")
    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<String>, grantResults: IntArray,
    ) {
        @Suppress("DEPRECATION")
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        render(Link.state)
        onPermissionsResult(permissions, grantResults)
        if (pickAfterGrant) {
            pickAfterGrant = false
            if (Permission.LOCAL_NETWORK.granted(this)) openPicker()
        }
    }

    override fun onResume() {
        super.onResume()
        FindPhone.stop(this)        // opening the app means they found the phone
        render(Link.state)          // permissions and the same switches in Settings may have changed
        val _ = explainGreyedOut()
        if (intent.action == ACTION_PICK_FILES) {
            intent.action = null        // coming back from the picker must not open it again
            if (store.isPaired) {
                if (store.fileTransfer) pick() else startActivity(Intent(this, FileSettingsActivity::class.java))
            }
        }
        if (intent.getBooleanExtra(EXTRA_REVIEW, false)) {
            intent.removeExtra(EXTRA_REVIEW)
            (Link.state as? Link.State.KeyChanged)?.let { warnKeyChange(it.peerName, it.sas) }
        }
        if (pairRequested) {
            pairRequested = false
            intent.removeExtra(EXTRA_PAIR)      // a rotation must not open the picker again
            openPicker()
        }
        // At most daily, and only when the app is opened: the phone never polls (ENERGY rule 1).
        // A check that starts now offers when it is done; the stored result may be stale.
        val checking = runUpdateCheckIfDue(store) {
            if (isFinishing) return@runUpdateCheckIfDue
            render(Link.state)
            offerUpdate()
        }
        if (!checking) offerUpdate()
    }

    /**
     * Focus is the one moment Android lets an app read the clipboard, so opening AndroMac is
     * when a copy made on the phone can reach the Mac without a tap.
     */
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) ClipboardBridge(this, store).sendCurrentClipIfNew()
    }

    override fun onStop() {
        started = false
        pages[tab]?.onHide()
        Link.removeListener(listener)
        Link.onMoved = null
        if (watchingMac) Link.watchMac(this, false)
        watchingMac = false
        Updater.removeListener(installChanged)
        // A rotation takes the unanswered offer along to the new screen; anything else counts as Later.
        if (dialog is MainDialog.Update && isChangingConfigurations) updateOffered = false
        if (!isChangingConfigurations) updatedTo = null
        // The dialogs go with the screen; render() brings back a pairing, and this the warning.
        if (dialog is MainDialog.KeyChanged) intent.putExtra(EXTRA_REVIEW, true)
        dialog = null
        reopenPicker = search != null && isChangingConfigurations
        search?.close()
        search = null
        super.onStop()
    }

    /** The Mac list is open while the phone turns: the new screen opens it again. */
    private var reopenPicker = false

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(KEY_PICKING, reopenPicker)
        outState.putInt(KEY_TAB, tab)
        outState.putBoolean(EXTRA_REVIEW, intent.getBooleanExtra(EXTRA_REVIEW, false))
    }

    // ---------------------------------------------------------------- rendering

    private fun render(state: Link.State) {
        val paired = store.isPaired
        // Away from the Mac: when it was last connected, as a chat app shows a contact's last seen.
        fun lastSeen() = store.activeMac?.let {
            // Confirmed here and never connected: the Mac is still waiting for its own click.
            if (it.lastSeen > 0) getString(R.string.mac_last_seen, ago(it.lastSeen)) else getString(R.string.pair_finish_on_mac)
        }.orEmpty()
        val guide = if (paired) null else guideState()
        // Mobile data too, when the Mac has a way in from elsewhere, as the service dials it then.
        fun hasNetwork() = guide?.wifiOk ?: (lanIpv4() != null || hasVpn() ||
            store.remoteMac != null && getSystemService(ConnectivityManager::class.java).activeNetwork != null)
        // The Mac's name as soon as it is known: the saved one, or the one met while pairing.
        val mac = store.pairedName
        val dot = stateColor(state)
        val forgottenBy = store.forgottenBy.takeIf { state == Link.State.Stopped }
        val macName = if (state is Link.State.Connected) state.peerName else mac.ifEmpty { forgottenBy?.ifEmpty { null } }
        val status = getString(when (state) {
            is Link.State.Connected -> R.string.state_connected
            is Link.State.Searching -> when {
                // Unpaired, only the Mac just picked is dialled.
                !paired -> if (hasNetwork()) R.string.state_connecting else R.string.state_searching
                Link.waiting -> R.string.state_waiting_mac
                mac.isNotEmpty() -> R.string.state_connecting
                else -> R.string.state_waiting_mac
            }
            is Link.State.NeedsPairing -> R.string.state_waiting_approval
            is Link.State.KeyChanged -> R.string.state_key_changed
            Link.State.Stopped -> when {
                !paired -> R.string.state_unpaired
                Link.resting -> R.string.state_disconnected
                else -> R.string.state_offline
            }
        })

        // The Mac's address is a diagnostic detail: Settings → Connection shows it, the home screen does not.
        val detail = when (state) {
            is Link.State.Connected -> ""
            is Link.State.NeedsPairing -> getString(R.string.pair_code_with, state.peerName, state.sas.chunked(3).joinToString(" "))
            is Link.State.KeyChanged -> getString(R.string.key_changed_tap)
            is Link.State.Searching -> when {
                !hasNetwork() -> getString(R.string.onboarding_step2_none)
                paired -> lastSeen()
                else -> ""
            }
            // Unpaired: the Macs the last browse saw, never a prompt for one of them.
            Link.State.Stopped -> when {
                Link.resting -> getString(if (store.autoConnect) R.string.disconnected_note else R.string.auto_connect_off)
                paired -> lastSeen()
                forgottenBy != null -> getString(R.string.mac_forgot_phone)
                Link.discoveredMacs.isNotEmpty() ->
                    getString(R.string.macs_found, Link.discoveredMacs.keys.joinToString(", "))
                else -> ""
            }
        }

        // The primary action only when there is something to do: while connected or connecting, none.
        val showPrimary = when (state) {
            is Link.State.Connected -> false
            is Link.State.Searching -> if (paired) Link.waiting && hasNetwork() else !hasNetwork()
            else -> true
        }
        val primary = getString(when {
            state is Link.State.NeedsPairing -> R.string.pairing_review
            state is Link.State.KeyChanged -> R.string.key_changed_review
            paired -> R.string.connection_now
            else -> R.string.pair
        })

        val missing = Permission.missingRequired(this)
        val showPermissions = missing.isNotEmpty() && store.permissionsDismissed != missing.joinToString(",") { it.name }
        val newer = newerRelease(store)

        // What the Mac plays is asked for once per link: a reconnect starts a new session there.
        val answers = state is Link.State.Connected && Link.macControllable == true
        val controllable = tab == HOME && answers
        if (controllable != watchingMac) {
            watchingMac = controllable
            Link.watchMac(this, controllable)
        }
        val system = if (controllable) Link.macSystem else null
        val player = system?.takeIf { it.allowed }
        // Back on this screen, what played before stays until the Mac has answered.
        val asked = answers && system == null

        ui = MainUiState(
            card = CardState(
                title = macName ?: getString(R.string.connection_title),
                status = listOfNotNull(
                    status,
                    store.macBatteryLabel(state, includeName = false).takeIf { store.isPaired },
                ).joinToString(" · "),
                dot = dot,
                detail = detail.ifEmpty { null }?.takeIf { it != macName },
                primaryLabel = if (showPrimary) primary else null,
                connected = state is Link.State.Connected,
                busy = state is Link.State.Searching && hasNetwork() && !Link.waiting,
                shape = store.macShape,
            ),
            cardClickable = paired || store.savedMacs.isNotEmpty(),
            missingPermissions = if (showPermissions) missing else emptyList(),
            updateBody = newer?.let { updateCardBody(it) },
            updatedTo = updatedTo,
            versionMismatch = versionMismatch(state),
            guide = guide,
            notifications = store.syncNotifications && Permission.NOTIFICATION_ACCESS.granted(this),
            clipboard = store.syncClipboard,
            // The Mac tells its volume and the position with it: a song that just goes on is no reason to draw again.
            track = if (asked) ui?.track else player?.track?.let { now -> ui?.track?.takeIf { it.goesOn(now) } ?: now },
            canPlay = if (asked) ui?.canPlay == true else player?.player == true,
            mustAsk = if (asked) ui?.mustAsk == true else player?.ask == true,
            canSendClip = Link.isConnected,
            canSendFiles = paired && store.fileTransfer,
        )

        if (state is Link.State.NeedsPairing) confirmPairing(state)
    }

    /** By release number alone: two builds of one release speak the same protocol. */
    private fun macIsOlder(mac: Version): Boolean {
        val me = currentVersion()
        return compareValuesBy(mac, me, { it.major }, { it.minor }, { it.patch }) < 0
    }

    private fun versionMismatch(state: Link.State): String? {
        if (state !is Link.State.Connected) return null
        val mac = Link.macVersion ?: return null
        val me = currentVersion()
        if (mac.major == me.major && mac.minor == me.minor && mac.patch == me.patch) return null
        // Google Play has a new version days after the Mac at times, and brings it by itself.
        if (BuildConfig.FROM_PLAY && !macIsOlder(mac)) return null
        return getString(if (macIsOlder(mac)) R.string.version_mismatch_mac else R.string.version_mismatch_phone)
    }

    private fun hasMacs() = store.isPaired || store.savedMacs.isNotEmpty()

    /** The app has focus right now, so the clipboard can be read here without the helper activity. */
    private fun sendClipboard() {
        val message = ClipboardBridge(this, store).sendCurrentClip()
        Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
    }

    private fun open(screen: Class<out Activity>) = startActivity(Intent(this, screen))

    private fun pick() {
        Updater.holdForResult()
        pickFiles.launch("*/*")
    }

    /** Picked files go through the share target, so they queue exactly as a share from another app does. */
    private val pickFiles = registerForActivityResult(ActivityResultContracts.GetMultipleContents()) { uris ->
        if (uris.isEmpty()) return@registerForActivityResult
        ShareActivity.picked = uris
        startActivity(
            Intent(this, ShareActivity::class.java)
                .setAction(Intent.ACTION_SEND_MULTIPLE)
                .putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
        )
    }

    /**
     * The notes with Install now, Later and Skip this version, or a silent install once the user
     * leaves the app when allowed. Once per process and once per release: Later holds until the
     * app is next started, a skipped release never comes back, and the Updates screen still has
     * the button for whoever changes their mind.
     */
    private fun offerUpdate() {
        if (updateOffered || isFinishing) return
        updateOffered = offerOrInstallUpdate(store) { dialog = MainDialog.Update(it) }
    }

    // ---------------------------------------------------------------- pairing

    /** Local network access was asked for on the way to the Mac picker, which opens once it is granted. */
    private var pickAfterGrant = false

    private fun openPicker() {
        if (needsLocalNetwork()) { pickAfterGrant = true; return }
        if (search == null) search = MacSearch(this).also { it.search() }
    }

    private fun onPairTapped() {
        when (val s = Link.state) {
            is Link.State.NeedsPairing -> confirmPairing(s)
            is Link.State.KeyChanged -> warnKeyChange(s.peerName, s.sas)
            else -> when {
                needsLocalNetwork() -> pickAfterGrant = !store.isPaired
                store.isPaired -> LinkService.start(this, LinkService.ACTION_CONNECT)
                else -> openPicker()
            }
        }
    }

    private fun confirmPairing(state: Link.State.NeedsPairing) {
        if (dialog is MainDialog.Pairing) return
        dialog = MainDialog.Pairing(state.peerName, state.sas, state.peerKey, state.hybrid, state.shape)
    }

    private fun warnKeyChange(peerName: String, sas: String) {
        if (dialog is MainDialog.KeyChanged) return
        dialog = MainDialog.KeyChanged(peerName, sas)
    }

    /** A Mac with the name of a paired one and another key: said here, as only the user can tell which it is. */
    private fun pairingNote(peer: String) = getString(R.string.pairing_question) +
        if (store.savedMacs.any { it.name == peer }) "\n\n" + getString(R.string.pairing_same_name, peer) else ""

    /** Both screens share the body; only the title text and colour differ. */
    private fun pairingUi(
        title: String, warning: Boolean, peer: String, sas: String, note: String,
        confirm: String, dismiss: String, cancelable: Boolean, shape: Protocol.MacShape,
    ): PairingUi {
        // Several Macs on this network: name the others, so it is clear which one this is. The
        // peer is named by its advertised `n`, the list by service name: either may match.
        val others = Link.discoveredMacs.filter { (service, name) -> service != peer && name != peer }.keys
        return PairingUi(
            title = title, isWarning = warning, peer = peer,
            others = if (others.isEmpty()) null else getString(R.string.pairing_others, others.joinToString(", ")),
            // "123456" is shown as "123 456": the eye reads three digits at a time, so comparing goes faster.
            // A key-changed warning has no code (the attempt stops before one exists, PROTOCOL §3).
            sas = sas, note = note, confirm = confirm, dismiss = dismiss, cancelable = cancelable, shape = shape,
        )
    }

    /** The setup flow asked for the Mac picker; it opens once this screen is in front. */
    private var pairRequested = false

    companion object {
        const val EXTRA_PAIR = "pair"
        /** Ask about the Mac whose key changed. */
        const val EXTRA_REVIEW = "review"
        /** From the widget and the icon's shortcut: straight to the trackpad. */
        const val ACTION_CONTROL = "dev.andromac.CONTROL"

        private const val HOME = 0
        private const val CONTROL = 1
        private const val CLIPBOARD = 2
        private const val SETTINGS = 3
        private const val KEY_TAB = "tab"
        private val TABS = listOf(
            Tab(R.string.tab_home, R.drawable.ic_home, R.drawable.ic_home_on), Tab(R.string.tab_mac, R.drawable.ic_laptop, R.drawable.ic_laptop_on),
            Tab(R.string.sync_clipboard, R.drawable.ic_clipboard, R.drawable.ic_clipboard_on), Tab(R.string.settings_title, R.drawable.ic_settings, R.drawable.ic_settings_on),
        )
        private fun Intent.place() = if (action == ACTION_CONTROL) CONTROL else HOME
        /** From the widget: straight to the file picker. */
        const val ACTION_PICK_FILES = "dev.andromac.PICK_FILES"
        /** The launch offer was made (or an automatic install started) in this process. */
        private var updateOffered = false
    }
}

/** The dot beside the link's state, here and on the Connection page. */
internal fun android.content.Context.stateColor(state: Link.State) = Color(getColor(when (state) {
    is Link.State.Connected -> R.color.am_state_ok
    is Link.State.Searching, is Link.State.NeedsPairing -> R.color.am_state_pending
    is Link.State.KeyChanged -> R.color.am_state_alert
    Link.State.Stopped -> R.color.am_state_idle
}))
