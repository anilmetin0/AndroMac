// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.settings

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.text.format.DateUtils
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextIndent
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.sp
import dev.andromac.BuildConfig
import dev.andromac.core.Journal
import dev.andromac.R
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.Store
import dev.andromac.core.Version
import dev.andromac.feature.UpdateCheck
import dev.andromac.feature.Updater
import dev.andromac.ui.components.AndroMacScaffold
import dev.andromac.ui.components.ChoiceDialog
import dev.andromac.ui.components.GroupCard
import dev.andromac.ui.components.NavRow
import dev.andromac.ui.components.ReleaseNotes
import dev.andromac.ui.components.SectionHeader
import dev.andromac.ui.components.SwitchRow
import dev.andromac.ui.theme.AndroMacSpacing
import dev.andromac.ui.theme.setAndroMacContent

/**
 * The update check: on/off, automatic install, beta, and one button that does what the moment
 * needs ([UpdateCheck.action]): check, download and install with its progress, install what is
 * ready, or retry what failed. The release notes show while a newer build is known.
 */
class UpdateSettingsActivity : ComponentActivity() {

    private lateinit var store: Store
    private var checking = false
    /** The "install unknown apps" screen is open for us; back from it, the install goes on. */
    private var awaitingPermission = false
    private var permissionRefused = false
    /** Download and install once the running check has found the release with its assets. */
    private var installAfterCheck = false
    private val installChanged: (UpdateCheck.Step) -> Unit = { if (!isFinishing) refresh() }

    /** What the screen shows; [refresh] rebuilds it from the stores. */
    private data class Ui(
        val days: Int, val auto: Boolean, val beta: Boolean, val mayInstall: Boolean,
        val summary: String, val percent: Int?, val downloading: Boolean,
        val notes: AnnotatedString, val buttonEnabled: Boolean, val button: String,
    )

    private var ui by mutableStateOf<Ui?>(null)
    private var choosing by mutableStateOf(false)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        store = Store(this)
        if (BuildConfig.FROM_PLAY) {
            runCatching { startActivity(Updater.playPage(this)) }
            finish()
            return
        }
        // The permission screen can cost the process its life; the intent to install survives.
        awaitingPermission = savedInstanceState?.getBoolean(KEY_AWAITING) == true

        fakeUpdateIfAsked()
        when {
            // Install now in the dialog of the main screen: this screen shows the progress.
            savedInstanceState == null && intent.getBooleanExtra(EXTRA_INSTALL, false) -> installWhenFound()
            // A release restored from disk has no asset list; one request lets the button install it.
            !checkedThisProcess && store.updateFound != null -> check()
        }
        refresh()
        setAndroMacContent {
            val state = ui ?: return@setAndroMacContent
            if (choosing) ChoiceDialog(
                stringResource(R.string.update_check), EVERY.values.toList(), EVERY.keys.indexOf(state.days),
                onPick = { choosing = false; every(EVERY.keys.elementAt(it)) }, onDismiss = { choosing = false },
            )
            AndroMacScaffold(stringResource(R.string.update_title), onBack = ::finish) {
                item {
                    GroupCard {
                        block {
                            Column(Modifier.fillMaxWidth().padding(horizontal = AndroMacSpacing.inCard, vertical = AndroMacSpacing.l), verticalArrangement = Arrangement.spacedBy(AndroMacSpacing.m)) {
                                // One line: what the install is doing or why it stopped, else what the last check found.
                                Text(
                                    state.summary, style = MaterialTheme.typography.bodyMedium,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
                                )
                                if (state.downloading) {
                                    val percent = state.percent
                                    if (percent == null) LinearProgressIndicator(Modifier.fillMaxWidth())
                                    else LinearProgressIndicator(progress = { percent / 100f }, modifier = Modifier.fillMaxWidth())
                                }
                                ReleaseNotes(state.notes)
                                Button(shapes = ButtonDefaults.shapes(), onClick = ::primary, enabled = state.buttonEnabled, modifier = Modifier.fillMaxWidth()) { Text(state.button) }
                            }
                        }
                    }
                }
                item { SectionHeader(stringResource(R.string.update_section_check)) }
                item {
                    GroupCard {
                        item {
                            NavRow(stringResource(R.string.update_check), subtitle = stringResource(EVERY.getValue(state.days))) { choosing = true }
                        }
                        // Below Android 12 an app cannot update itself without asking.
                        if (Build.VERSION.SDK_INT >= 31) item {
                            SwitchRow(stringResource(R.string.update_auto), state.auto, {
                                autoInstallUpdates = it
                                if (it && !Updater.canInstall(this@UpdateSettingsActivity)) {
                                    val _ = openOutside(Updater.installPermissionIntent(this@UpdateSettingsActivity))
                                }
                                refresh()
                            }, subtitle = stringResource(if (state.mayInstall) R.string.update_ready else R.string.update_auto_ask), enabled = state.days > 0)
                        }
                        item {
                            SwitchRow(stringResource(R.string.update_beta), state.beta, {
                                betaUpdates = it
                                forgetFoundUpdate(store)
                                // One channel on both sides: the Mac moves its own switch (PROTOCOL §5).
                                Link.send(Protocol.updateChannel(it))
                                // Turning Beta on asks the beta channel at once: the switch is the consent. Off, only
                                // with the check on; stable never offers a lower build than the one running, so
                                // switching back is never a downgrade. A check still running for the old channel
                                // re-runs by itself ([runUpdateCheck]).
                                if (it || store.updateCheck) check() else refresh()
                            }, subtitle = stringResource(R.string.update_beta_hint))
                        }
                    }
                }
            }
        }
    }

    override fun onStart() {
        super.onStart()
        Updater.addListener(installChanged)
    }

    override fun onStop() {
        Updater.removeListener(installChanged)
        super.onStop()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(KEY_AWAITING, awaitingPermission)
    }

    /** Back from the permission screen or the system installer (a cancel may reach no receiver). */
    override fun onResume() {
        super.onResume()
        Updater.recheck(this)
        if (awaitingPermission) {
            awaitingPermission = false
            if (Updater.canInstall(this)) installWhenFound() else permissionRefused = true
        }
        refresh()
    }

    private fun every(days: Int) {
        store.updateCheck = days > 0
        if (days == 0) Updater.dropHeld()
        if (days > 0) store.updateDays = days
        if (days > 0 && UpdateCheck.due(store.updateLastCheck, System.currentTimeMillis(), days)) check() else refresh()
    }

    /** "Check now" works even while the automatic check is off: an explicit tap is consent. */
    private fun check() {
        if (checking) return refresh()
        checking = true
        refresh()
        runUpdateCheck(store) {
            checking = false
            // The user asked: what was found waits for their tap here, never for the silent install.
            manualCheckLabel = newerRelease(store)?.label
            if (installAfterCheck) {
                installAfterCheck = false
                newerRelease(store)?.takeIf { it.apk != null && it.checksums != null }?.let(::install)
            }
            refresh()
        }
    }

    /** The one button. */
    private fun primary() {
        val newer = newerRelease(store)
        when (UpdateCheck.action(checking, newer, Updater.state)) {
            UpdateCheck.Action.CHECK -> check()
            UpdateCheck.Action.WAIT -> Unit
            UpdateCheck.Action.OPEN_PAGE -> newer?.let { openReleasePage(it.url) }
            UpdateCheck.Action.DOWNLOAD, UpdateCheck.Action.INSTALL, UpdateCheck.Action.RETRY -> newer?.let(::install)
        }
        refresh()
    }

    private fun installWhenFound() {
        val newer = newerRelease(store)
        if (!checking && newer?.apk != null && newer.checksums != null) install(newer)
        else { installAfterCheck = true; check() }
    }

    /**
     * Download, verify and install now, the app in front: the system shows its confirmation if
     * it wants one. Without the "install unknown apps" permission there is nothing to hand the
     * APK to, so that screen opens first and [onResume] carries on.
     */
    private fun install(release: UpdateCheck.Release) {
        permissionRefused = false
        if (!Updater.canInstall(this)) {
            awaitingPermission = true
            val _ = openOutside(Updater.installPermissionIntent(this))
            return
        }
        Updater.install(this, release)
    }

    private fun refresh() {
        val step = Updater.state
        val newer = newerRelease(store)
        val action = UpdateCheck.action(checking, newer, step)
        val percent = (step as? UpdateCheck.Step.Downloading)?.percent
        ui = Ui(
            days = if (store.updateCheck) store.updateDays else 0, auto = autoInstallUpdates, beta = betaUpdates, mayInstall = Updater.canInstall(this),
            summary = when {
                checking -> getString(R.string.update_status_checking)
                permissionRefused && step !is UpdateCheck.Step.Downloading -> getString(R.string.update_permission)
                else -> updateStatus(store)
            },
            percent = percent, downloading = step is UpdateCheck.Step.Downloading,
            notes = newer?.let { releaseNotes(it) } ?: AnnotatedString(""),
            buttonEnabled = action != UpdateCheck.Action.WAIT,
            button = when (action) {
                UpdateCheck.Action.CHECK ->
                    getString(if (lastUpdateError != null) R.string.update_retry else R.string.update_check_now)
                UpdateCheck.Action.WAIT -> if (checking) getString(R.string.update_status_checking) else installLine() ?: ""
                UpdateCheck.Action.OPEN_PAGE -> getString(R.string.update_open_page)
                UpdateCheck.Action.DOWNLOAD -> getString(R.string.update_download_install)
                UpdateCheck.Action.INSTALL -> getString(R.string.update_install_now)
                UpdateCheck.Action.RETRY -> getString(R.string.update_retry)
            },
        )
    }

    companion object {
        /** Start the download and install as soon as the screen opens. */
        const val EXTRA_INSTALL = "install"
        private const val KEY_AWAITING = "awaiting_permission"
        /** Days between two checks, 0 for none. */
        private val EVERY = mapOf(
            UpdateCheck.EVERY[0] to R.string.update_daily, UpdateCheck.EVERY[1] to R.string.update_weekly,
            UpdateCheck.EVERY[2] to R.string.update_monthly, 0 to R.string.update_never,
        )
    }
}

// ---------------------------------------------------------------- shared with HomeActivity

/**
 * Debug builds only, for checking the update screens without a newer signed APK: a release
 * 99.0.0 with long notes whose APK is the real v1.1.0 download under a name its checksum file
 * does not list. It downloads with progress, verifies, and stops at the checksum error with
 * Retry; nothing is ever handed to the installer. The main screen offers it in the update dialog
 * (with automatic install off), the Updates screen shows it:
 * `adb shell am start -n dev.andromac.debug/dev.andromac.ui.MainActivity --ez fake_update true`
 */
fun Activity.fakeUpdateIfAsked() {
    if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE == 0 || !intent.getBooleanExtra("fake_update", false)) return
    val base = "https://github.com/${UpdateCheck.REPO}/releases/download/v1.1.0/"
    val items = (1..14).joinToString("\n") { "- Item $it of a made-up release, long enough to wrap onto a second line on a phone." }
    lastFound = UpdateCheck.Release(
        Version(99, 0, 0), "0000000", "https://github.com/${UpdateCheck.REPO}/releases/latest",
        listOf(
            UpdateCheck.Asset("AndroMac-99.0.0-android.apk", base + "AndroMac-1.1.0-android.apk", 288_062),
            UpdateCheck.Asset("SHA256SUMS.txt", base + "SHA256SUMS.txt", 190),
        ),
        build = 999_999, body = "## What's new\n\n### Added\n\n$items\n\n### Fixed\n\n$items",
    )
    lastFoundBeta = betaUpdates
    checkedThisProcess = true
}

/** The version this build reports, or 0.0.0 if the package info is somehow unreadable. */
fun Context.currentVersion(): Version = Version.find(versionLabel()) ?: Version(0, 0, 0)

/** The commit this build was made from; "local" outside CI (build.gradle.kts). */
fun Context.currentCommit(): String = getString(R.string.build_commit)

/** The CI run that built this copy, which is also the `versionCode`; 1 for local builds. */
fun Context.currentBuild(): Int =
    runCatching { packageManager.getPackageInfo(packageName, 0).longVersionCode.toInt() }.getOrDefault(0)

// Kept next to Store's update keys, in the same preferences file.
private fun Context.updatePrefs() = getSharedPreferences("andromac", Context.MODE_PRIVATE)

/** Default ON: at app open a newer build is downloaded, verified, and installed once the app is left. */
var Context.autoInstallUpdates: Boolean
    get() = updatePrefs().getBoolean("update_auto", true)
    set(v) {
        updatePrefs().edit().putBoolean("update_auto", v).apply()
        if (!v) Updater.dropHeld()
    }

/** Default OFF: follow the betas (the prereleases) too, not only stable releases. */
var Context.betaUpdates: Boolean
    get() = updatePrefs().getBoolean("update_beta", false)
    set(v) {
        if (v != betaUpdates) Updater.dropHeld()
        updatePrefs().edit().putBoolean("update_beta", v).apply()
    }

/**
 * What the last check in this process found, with its assets and notes, and on which channel
 * (true for beta); [Store] keeps only the version, commit, build and page. Null until a check ran.
 */
private var lastFound: UpdateCheck.Release? = null
private var lastFoundBeta = false
private var checkedThisProcess = false
/** Checks running in this process. Main thread only. */
private var checksInFlight = 0

/** The release the last manual "Check now" found: offered on screen, so not installed behind it. */
private var manualCheckLabel: String? = null

/**
 * The release to offer, while it is still newer than what is running and belongs to the channel
 * the Beta switch is on now.
 */
fun Activity.newerRelease(store: Store): UpdateCheck.Release? {
    if (BuildConfig.FROM_PLAY) return null
    val beta = betaUpdates
    if (checkedThisProcess) return lastFound?.takeIf { lastFoundBeta == beta }
    val stored = store.updateFound?.takeIf { store.updateFoundBeta == beta } ?: return null
    return stored.takeIf { UpdateCheck.isNewer(it, currentVersion(), currentBuild(), currentCommit(), beta) }
}

/** The Beta switch moved: what either channel found before is no answer for the other. */
private fun forgetFoundUpdate(store: Store) {
    lastFound = null
    store.updateFound = null
}

/**
 * The Mac's Beta versions switch moved (PROTOCOL §5): this side follows the same channel. The
 * next app open checks it, whenever the last check was. Main thread only.
 */
fun Context.followUpdateChannel(beta: Boolean, store: Store) {
    if (betaUpdates == beta) return
    betaUpdates = beta
    forgetFoundUpdate(store)
    store.updateLastCheck = 0
}

private var lastUpdateError: String? = null

/**
 * Runs the check now and stores the outcome; [done] runs on the UI thread. The error is not
 * persisted: a flaky network at one launch should not show a warning at the next.
 */
fun Activity.runUpdateCheck(store: Store, done: () -> Unit) {
    val beta = betaUpdates
    checksInFlight++
    UpdateCheck.checkAsync(currentVersion(), currentBuild(), currentCommit(), beta) { result ->
        runOnUiThread {
            checksInFlight--
            // The Beta switch moved while this ran: the answer is for the other channel. Ask again.
            if (beta != betaUpdates) { runUpdateCheck(store, done); return@runOnUiThread }
            result.onSuccess { release ->
                lastFound = release
                lastFoundBeta = beta
                checkedThisProcess = true
                store.updateFound = release
                store.updateFoundBeta = beta
                store.updateLastCheck = System.currentTimeMillis()
                lastUpdateError = null
            }.onFailure { e ->
                lastUpdateError = e.javaClass.simpleName
                Journal.w("update check failed", e)
            }
            done()
        }
    }
}

/**
 * The automatic check: on, and due. Called when the main screen opens.
 * True when a check is running afterwards: then its [done] is where the offer belongs, not now.
 */
fun Activity.runUpdateCheckIfDue(store: Store, done: () -> Unit): Boolean {
    announceIfUpdated()
    if (!store.updateCheck) return false
    if (checksInFlight > 0) return true
    val due = UpdateCheck.due(store.updateLastCheck, System.currentTimeMillis(), store.updateDays)
    // A release restored from disk carries no asset list or notes. A pending offer is worth one
    // request even before it is due.
    val incomplete = store.updateFound != null && !checkedThisProcess
    if (!due && !incomplete) return false
    runUpdateCheck(store, done)
    return true
}

/**
 * The scheduled check, also when the link to the Mac comes up, so a phone whose app is rarely opened
 * still hears of a new build. No timer of its own: the connection is the moment, and the network
 * is up. It installs only where automatic install at app open would (on, Android 12+, allowed to
 * install, not metered, not skipped); otherwise a release not skipped gets one notification per
 * process ([Updater.announce]). Main thread only.
 */
fun Context.updateInBackgroundIfDue(store: Store) {
    if (!store.updateCheck || checksInFlight > 0 || !Updater.idle) return
    if (!UpdateCheck.due(store.updateLastCheck, System.currentTimeMillis(), store.updateDays)) return
    if (failedAt != 0L && SystemClock.elapsedRealtime() - failedAt < DateUtils.HOUR_IN_MILLIS) return
    val beta = betaUpdates
    val version = currentVersion(); val build = currentBuild(); val commit = currentCommit()
    checksInFlight++
    UpdateCheck.checkAsync(version, build, commit, beta) { result ->
        android.os.Handler(mainLooper).post {
            checksInFlight--
            // Up to date (null) is an answer too: without it every reconnect would ask GitHub again.
            failedAt = if (result.isFailure) SystemClock.elapsedRealtime() else 0
            if (result.isFailure || beta != betaUpdates) return@post
            val release = result.getOrNull()
            lastFound = release
            lastFoundBeta = beta
            checkedThisProcess = true
            store.updateFound = release
            store.updateFoundBeta = beta
            store.updateLastCheck = System.currentTimeMillis()
            if (release == null || release.label == store.updateSkipped || !UpdateCheck.isNewer(release, version, build, commit, beta)) return@post
            val metered = getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered
            if (autoInstallUpdates && Build.VERSION.SDK_INT >= 31 && !metered && Updater.canInstall(this) &&
                release.apk != null && release.checksums != null
            ) Updater.install(this, release, whenAway = true)
            else if (announcedLabel != release.label) { announcedLabel = release.label; Updater.announce(this, release) }
        }
    }
}

/** When [updateInBackgroundIfDue] last got no answer: a link that drops often must not ask on each return. */
private var failedAt = 0L

/** The release [updateInBackgroundIfDue] last put in a notification, so a day later it is not said again. */
private var announcedLabel: String? = null

/**
 * The Mac's user tapped Update for this phone: the check above without its daily, automatic and
 * metered gates, since a person asked. What it cannot do by itself it says in a notification:
 * Android blocks opening a screen from the background. Main thread only.
 */
fun Context.updateNow(store: Store) {
    if (BuildConfig.FROM_PLAY) return Updater.announce(this, getString(R.string.settings_updates), getString(R.string.update_on_play))
    if (checksInFlight > 0 || !Updater.idle) return
    val beta = betaUpdates
    val version = currentVersion(); val build = currentBuild(); val commit = currentCommit()
    checksInFlight++
    UpdateCheck.checkAsync(version, build, commit, beta) { result ->
        android.os.Handler(mainLooper).post {
            checksInFlight--
            val release = result.getOrElse {
                Updater.announce(
                    this, getString(R.string.settings_updates),
                    getString(if (it is UpdateCheck.Busy) R.string.update_status_busy else R.string.update_status_error),
                )
                return@post
            } ?: return@post
            lastFound = release
            lastFoundBeta = beta
            store.updateFound = release
            store.updateFoundBeta = beta
            store.updateLastCheck = System.currentTimeMillis()
            if (!UpdateCheck.isNewer(release, version, build, commit, beta)) return@post
            if (release.apk != null && release.checksums != null && Updater.canInstall(this)) {
                Updater.install(this, release, whenAway = true)
            } else Updater.announce(this, release)
        }
    }
}

/** One line: what the install is doing or why it stopped, else what the last check found. */
fun Activity.updateStatus(store: Store): String {
    installLine()?.let { return it }
    if (lastUpdateError == UpdateCheck.Busy::class.java.simpleName) return getString(R.string.update_status_busy)
    if (lastUpdateError != null) return getString(R.string.update_status_error)
    val last = store.updateLastCheck
    if (last == 0L) return getString(R.string.update_status_never)
    val ago = ago(last)
    val newer = newerRelease(store)
    return if (newer == null) getString(R.string.update_status_uptodate, ago)
    else getString(R.string.update_status_available, newer.label, ago)
}

/** What the installer is doing, or why it stopped, in one line. Null while it has nothing to say. */
fun Activity.installLine(): String? = when (val s = Updater.state) {
    UpdateCheck.Step.Idle -> null
    is UpdateCheck.Step.Downloading ->
        s.percent?.let { getString(R.string.update_downloading_percent, it) } ?: getString(R.string.update_downloading)
    UpdateCheck.Step.Verifying -> getString(R.string.update_verifying)
    UpdateCheck.Step.Ready -> getString(R.string.update_ready)
    UpdateCheck.Step.Installing -> getString(R.string.update_installing)
    UpdateCheck.Step.Confirm -> getString(R.string.update_confirm)
    is UpdateCheck.Step.Failed -> getString(when (s.problem) {
        UpdateCheck.Problem.NETWORK -> R.string.update_failed_network
        UpdateCheck.Problem.CHECKSUM -> R.string.update_failed_checksum
        UpdateCheck.Problem.NO_ASSET -> R.string.update_failed_no_asset
        UpdateCheck.Problem.CANCELLED -> R.string.update_failed_cancelled
        UpdateCheck.Problem.CONFLICT -> R.string.update_failed_conflict
        UpdateCheck.Problem.STORAGE -> R.string.update_failed_storage
        UpdateCheck.Problem.INSTALL ->
            if (Build.MANUFACTURER.equals("samsung", ignoreCase = true)) R.string.update_failed_install_samsung else R.string.update_failed_install
    })
}

/** The main screen's update card: the install's progress while there is any, else the offer. */
fun Activity.updateCardBody(release: UpdateCheck.Release): String =
    installLine() ?: getString(R.string.update_card_body, release.label)

/** The Updates screen, starting the download and install at once. */
fun Activity.startUpdateInstall() {
    startActivity(Intent(this, UpdateSettingsActivity::class.java).putExtra(UpdateSettingsActivity.EXTRA_INSTALL, true))
}

/** The build this phone was just updated to, for the home screen's card; gone once the app is left. */
internal var updatedTo: String? = null

/** The first open of a different build than last time says so, once. */
private fun Activity.announceIfUpdated() {
    val running = versionLabel()
    val last = updatePrefs().getString("update_last_run", "") ?: ""
    if (last == running) return
    updatePrefs().edit().putString("update_last_run", running).apply()
    if (last.isNotEmpty()) updatedTo = running.substringBefore(" (")
}

/**
 * At app open, for the release the last check found: with automatic install on (Android 12+,
 * install permission granted, not on a metered network, no failed attempt in this process) it
 * downloads now and installs once the app is left; otherwise [onOffer] gets the release for the
 * dialog with the release notes, Install now, Later and Skip this version.
 * False when there is nothing to offer yet (checking is off, or a check is still running), so
 * the caller can try again later.
 */
fun Activity.offerOrInstallUpdate(store: Store, onOffer: (UpdateCheck.Release) -> Unit): Boolean {
    if (!store.updateCheck || checksInFlight > 0) return false
    val release = newerRelease(store) ?: return false
    if (release.label == store.updateSkipped) return false
    // A metered network is the user's data plan: the download waits for a tap on Install now.
    val metered = getSystemService(ConnectivityManager::class.java).isActiveNetworkMetered
    if (release.label == manualCheckLabel) return true
    if (autoInstallUpdates && !metered && Build.VERSION.SDK_INT >= 31 && release.apk != null &&
        release.checksums != null && Updater.canInstall(this) && Updater.state !is UpdateCheck.Step.Failed
    ) {
        Updater.install(this, release, whenAway = true)
        return true
    }
    onOffer(release)
    return true
}

/**
 * The release notes as text: headings bold, bullets with a hanging indent, inline Markdown reduced
 * to its text, a blank line as half a line. The "What's new" heading goes: the dialog and the
 * card already say it. In the app's language when the release has them in it,
 * in English otherwise.
 */
fun Activity.releaseNotes(release: UpdateCheck.Release): AnnotatedString {
    return notesText(UpdateCheck.notes(release.body, resources.configuration.locales[0]))
}

/** [releaseNotes] for any Markdown of ours. */
internal fun notesText(markdown: String): AnnotatedString = buildAnnotatedString {
    for (line in markdown.lines()) {
        val t = line.trim()
        if (length == 0 && (t.isEmpty() || t == "## What's new" || t == "## Yenilikler")) continue
        if (length > 0) append('\n')
        when {
            t.isEmpty() -> withStyle(SpanStyle(fontSize = 7.sp)) { append(' ') }
            t.startsWith("#") -> withStyle(SpanStyle(fontWeight = FontWeight.Bold)) {
                append(UpdateCheck.inline(t.trimStart('#').trim()))
            }
            t.startsWith("- ") || t.startsWith("* ") -> withStyle(ParagraphStyle(textIndent = TextIndent(0.sp, 14.sp))) {
                append("\u2022  ")
                // "**A page for each app.** Choose …": what it is about stands out.
                val lead = LEAD.matchAt(t, 2)
                if (lead != null) withStyle(SpanStyle(fontWeight = FontWeight.Medium)) { append(UpdateCheck.inline(lead.groupValues[1])) }
                append(UpdateCheck.inline(t.substring(lead?.range?.last?.plus(1) ?: 2)))
            }
            else -> append(UpdateCheck.inline(t))
        }
    }
}

internal val LEAD = Regex("""\*\*(.+?)\*\*""")

/** The release page, never anything else: [UpdateCheck.parse] already pinned the host. */
fun Activity.openReleasePage(url: String) {
    if (!url.startsWith("https://github.com/")) return
    val _ = openOutside(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
}

/** A page the user comes back from: a new icon or a held update waits for that, as both close the app. */
fun Activity.openOutside(page: Intent): Boolean {
    Updater.holdForResult()
    return runCatching { startActivity(page) }.onFailure { Updater.holdForResult(false) }.isSuccess
}
