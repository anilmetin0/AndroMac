// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.ui.setup

import android.app.Activity
import android.app.AlertDialog
import android.app.NotificationManager
import android.companion.AssociationInfo
import android.companion.AssociationRequest
import android.companion.BluetoothDeviceFilter
import android.companion.CompanionDeviceManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentSender
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.os.SystemClock
import android.os.Process
import android.provider.Settings
import android.widget.Toast
import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import dev.andromac.BuildConfig
import dev.andromac.R
import dev.andromac.core.Store
import dev.andromac.feature.BluetoothPair
import dev.andromac.feature.CallBridge
import dev.andromac.feature.CopyWatcher
import dev.andromac.feature.NotificationRelay
import dev.andromac.feature.SmsBridge
import dev.andromac.feature.Updater
import dev.andromac.net.LinkService
import dev.andromac.ui.components.GroupScope
import dev.andromac.ui.components.SegmentRow
import dev.andromac.ui.settings.openOutside
import dev.andromac.ui.theme.LocalStatusColors

/**
 * Every permission the app can ask for, in the order they should be granted.
 *
 * One list feeds every surface: the card on the main screen (required ones only), the setup flow
 * and the Permissions screen. A check written three times drifted three ways before this.
 *
 * [runtime] names the permission when Android has a dialog for it; [grant] asks with that dialog
 * and falls back to [settingsIntent] once Android stops showing it. [minSdk] is where the
 * permission starts to exist: below it the entry is left out and counts as granted. The names are
 * strings rather than the `Manifest.permission` fields, which only exist from that same API level.
 * [listed] false keeps an entry off the shared lists; the one screen that needs it asks for it.
 */
enum class Permission(
    val titleRes: Int,
    val noteRes: Int,
    val kind: Kind,
    val runtime: String? = null,
    private val minSdk: Int = 0,
    val listed: Boolean = true,
) {

    /** Android 17+: without it the phone cannot find or reach the Mac at all. */
    LOCAL_NETWORK(
        R.string.setup_local_network_title, R.string.setup_local_network_note, Kind.REQUIRED,
        "android.permission.ACCESS_LOCAL_NETWORK", 37,
    ) {
        /** After a denial only the app's page can grant it. */
        override fun settingsIntent(ctx: Context): Intent = appDetails(ctx)
    },

    POST_NOTIFICATIONS(
        R.string.setup_post_notif_title, R.string.setup_post_notif_note, Kind.REQUIRED,
        "android.permission.POST_NOTIFICATIONS", 33,
    ) {
        override fun settingsIntent(ctx: Context): Intent =
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, ctx.packageName)
    },

    NOTIFICATION_ACCESS(R.string.setup_notif_title, R.string.setup_notif_note, Kind.REQUIRED) {
        /**
         * A substring match is NOT enough: the release package is `dev.andromac` and the debug
         * package is `dev.andromac.debug`. With only the debug variant enabled, release used to
         * report the access as "granted".
         */
        override fun granted(ctx: Context): Boolean =
            ctx.getSystemService(NotificationManager::class.java)
                .isNotificationListenerAccessGranted(ComponentName(ctx, NotificationRelay::class.java))

        /** AndroMac's own page with the switch; before Android 11 only the list of every app exists. */
        override fun settingsIntent(ctx: Context): Intent =
            if (Build.VERSION.SDK_INT < 30) Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
            else Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS).putExtra(
                Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                ComponentName(ctx, NotificationRelay::class.java).flattenToString(),
            )

        override val disclosure = R.string.disclosure_notifications

        /** Some phones, Xiaomi's among them, end it and do not start it again while the switch still reads on. */
        override fun stopped(ctx: Context): Boolean = granted(ctx) && !NotificationRelay.isBound &&
            SystemClock.elapsedRealtime() - Process.getStartElapsedRealtime() > 10_000

        override val stoppedRes = R.string.setup_notif_stopped
    },

    /**
     * Android 15+ gives a notification with a one-time code to a linked device's app only; every other reads
     * "Sensitive notification content hidden". Android 17 keeps such an SMS from them for three hours too.
     */
    CODES(R.string.setup_codes_title, R.string.setup_codes_note, Kind.RECOMMENDED, minSdk = 35) {
        override fun granted(ctx: Context): Boolean = !applies || Build.VERSION.SDK_INT < 33 ||
            ctx.getSystemService(CompanionDeviceManager::class.java)?.myAssociations?.isNotEmpty() != false

        override fun settingsIntent(ctx: Context): Intent = appDetails(ctx)
    },

    BATTERY(R.string.setup_battery_title, R.string.setup_battery_note, Kind.RECOMMENDED) {
        override fun granted(ctx: Context): Boolean =
            ctx.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(ctx.packageName)

        @Suppress("BatteryLife")
        override fun settingsIntent(ctx: Context): Intent =
            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:${ctx.packageName}"))
    },

    /**
     * "Nearby devices" on Android 12+: the Mac asks the phone to bond over Bluetooth so it can act
     * as a hands-free device for calls (feature/BluetoothPair.kt).
     */
    BLUETOOTH_CONNECT(
        R.string.setup_bt_title, R.string.setup_bt_note, Kind.OPTIONAL,
        "android.permission.BLUETOOTH_CONNECT", 31,
    ) {
        override fun settingsIntent(ctx: Context): Intent = appDetails(ctx)
    },

    /** Messages on the Mac (feature/SmsBridge.kt): reading and sending, one Android dialog for both. */
    SMS(
        R.string.setup_sms_title, R.string.setup_sms_note, Kind.OPTIONAL, "android.permission.READ_SMS",
    ) {
        override val runtimes = listOf("android.permission.READ_SMS", "android.permission.SEND_SMS")
        override val disclosure = R.string.disclosure_sms
        override fun settingsIntent(ctx: Context): Intent = appDetails(ctx)
    },

    /** Only names for the numbers in Messages, so it is asked for there and not listed elsewhere. */
    CONTACTS(
        R.string.setup_contacts_title, R.string.setup_contacts_note, Kind.OPTIONAL,
        "android.permission.READ_CONTACTS", listed = false,
    ) {
        override val disclosure = R.string.disclosure_sms
        override fun settingsIntent(ctx: Context): Intent = appDetails(ctx)
    },

    /** The Mac's Calls page (feature/CallBridge.kt): the log and the names to call, one Android dialog each. */
    CALL_LOG(
        R.string.setup_call_log_title, R.string.setup_call_log_note, Kind.OPTIONAL, "android.permission.READ_CALL_LOG",
    ) {
        override val runtimes = listOf("android.permission.READ_CALL_LOG", "android.permission.READ_CONTACTS")
        override val disclosure = R.string.disclosure_calls
        override fun settingsIntent(ctx: Context): Intent = appDetails(ctx)
    },

    DND(R.string.setup_dnd_title, R.string.setup_dnd_note, Kind.OPTIONAL) {
        /** Without it Android refuses to let the Mac silence the phone. */
        override fun granted(ctx: Context): Boolean =
            ctx.getSystemService(NotificationManager::class.java).isNotificationPolicyAccessGranted

        /** AndroMac's own page; Android has it without a public name, and [grant] falls back when it is missing. */
        override fun settingsIntent(ctx: Context): Intent =
            Intent("android.settings.NOTIFICATION_POLICY_ACCESS_DETAIL_SETTINGS", Uri.parse("package:${ctx.packageName}"))
    },

    OVERLAY(R.string.setup_overlay_title, R.string.setup_overlay_note, Kind.OPTIONAL) {
        /**
         * Needs SYSTEM_ALERT_WINDOW in the manifest. Without that line the app is missing from
         * Android's "Display over other apps" list and this always returns false.
         */
        override fun granted(ctx: Context): Boolean = Settings.canDrawOverlays(ctx)

        override fun settingsIntent(ctx: Context): Intent =
            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:${ctx.packageName}"))
    },

    /** Phone copies reach the Mac on their own; without it only the tile, the share sheet or the Mac's panel send them. */
    COPY_WATCHER(R.string.setup_accessibility_title, R.string.copy_watcher_description, Kind.OPTIONAL) {
        override fun granted(ctx: Context): Boolean = CopyWatcher.running

        override fun stopped(ctx: Context): Boolean = CopyWatcher.isStuck(ctx)

        override fun settingsIntent(ctx: Context): Intent = accessibility(ctx)
    };

    /** Whether this Android version has the permission at all. */
    val applies: Boolean get() = Build.VERSION.SDK_INT >= minSdk

    /** What the runtime dialog asks for: [runtime], plus any that Android grants with it. */
    open val runtimes: List<String> = listOfNotNull(runtime)

    /**
     * On in Settings but not working: after a crash Android keeps an accessibility service off
     * until it is turned off and on again, and "Allow" read as if it had never been turned on.
     */
    open fun stopped(ctx: Context): Boolean = false

    open val stoppedRes = R.string.copy_watcher_stuck_body

    /** A runtime permission is granted when Android says so; the others override this. */
    open fun granted(ctx: Context): Boolean =
        !applies || runtimes.all { ctx.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }

    abstract fun settingsIntent(ctx: Context): Intent

    /** Google Play wants the data and its use named, and agreed to, before Android's own question. */
    open val disclosure: Int? = null

    /** Required: a mirror that mirrors nothing without it. Recommended: it works, but drops. */
    enum class Kind { REQUIRED, RECOMMENDED, OPTIONAL }

    companion object {
        // SDK membership is fixed for the process. Grant checks must stay live.
        // Google Play's build has none of these (src/play/AndroidManifest.xml).
        private val offPlay = if (BuildConfig.FROM_PLAY) setOf(SMS, CONTACTS, CALL_LOG, OVERLAY, COPY_WATCHER) else emptySet()
        private val listedPermissions = entries.filter { it.listed && it.applies && it !in offPlay }
        private val byKind = listedPermissions.groupBy { it.kind }

        /** Every permission this Android version has, in order. */
        fun current(kind: Kind? = null): List<Permission> =
            if (kind == null) listedPermissions else byKind[kind].orEmpty()

        fun missing(ctx: Context): List<Permission> = current().filter { !it.granted(ctx) }
        fun missingRequired(ctx: Context): List<Permission> = current(Kind.REQUIRED).filter { !it.granted(ctx) }

        /** "All granted" or "2 not granted", for the row summaries. */
        fun summary(ctx: Context): String {
            val n = current().count { !it.granted(ctx) }
            return if (n == 0) ctx.getString(R.string.permissions_all_granted)
            else ctx.resources.getQuantityString(R.plurals.permissions_missing, n, n)
        }

        /** The list scrolled to AndroMac, whose line lights up; only system apps may open the page behind it. */
        fun accessibility(ctx: Context): Intent {
            val service = ComponentName(ctx, CopyWatcher::class.java).flattenToString()
            return Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                .putExtra(FRAGMENT_KEY, service)
                .putExtra(":settings:show_fragment_args", Bundle().apply { putString(FRAGMENT_KEY, service) })
        }

        private const val FRAGMENT_KEY = ":settings:fragment_args_key"

        fun appDetails(ctx: Context): Intent =
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${ctx.packageName}"))

        const val REQ_GRANT = 7
    }
}

/**
 * Ask for [permission] the way Android allows: its runtime dialog while Android still shows one,
 * else the settings screen that grants it. Android does not say whether the dialog would appear,
 * so the app remembers what it asked for: asked before and no rationale means the user denied it
 * for good, and only Settings can change that now.
 */
fun Activity.grant(permission: Permission) = grant(listOf(permission))

/**
 * Several at once, in one request: Android shows their dialogs one after another. Settings, for
 * the first missing one, only when none of them can still be asked for.
 */
fun Activity.grant(permissions: List<Permission>, disclosed: Boolean = false) {
    val missing = permissions.filter { !it.granted(this) }.ifEmpty { return }
    val disclosure = missing.firstNotNullOfOrNull { it.disclosure }
    if (BuildConfig.FROM_PLAY && disclosure != null && !disclosed) {
        AlertDialog.Builder(this).setTitle(missing.first().titleRes).setMessage(disclosure)
            .setPositiveButton(R.string.permission_allow) { _, _ -> grant(permissions, disclosed = true) }
            .setNegativeButton(android.R.string.cancel, null)
            .show()
        return
    }
    Updater.holdForResult()
    val store = Store(this)
    // Each on its own: the call log may be allowed and the contacts asked with it denied.
    val askable = missing.filter { p ->
        p.runtimes.any {
            checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED &&
                (it !in store.permissionsAsked || shouldShowRequestPermissionRationale(it))
        }
    }
    if (askable.isNotEmpty()) {
        store.permissionsAsked += askable.flatMap { it.runtimes }
        requestPermissions(askable.flatMap { it.runtimes }.toTypedArray(), Permission.REQ_GRANT)
        return
    }
    if (missing.first() == Permission.CODES) return linkMac()
    // Some builds drop one of these screens (the battery exemption most often); the app's own page is always there.
    val first = missing.first()
    // No result comes back from there, and the tap is the opt-in, as in [onPermissionsResult].
    if (first == Permission.SMS) store.sms = true
    if (first == Permission.CALL_LOG) store.calls = true
    sentToAccess = first == Permission.NOTIFICATION_ACCESS
    runCatching { startActivity(first.settingsIntent(this)) }
        .onFailure { startActivity(Permission.appDetails(this)) }
}

/** [grant] has just opened the page with the notification access switch. */
private var sentToAccess = false

/**
 * For `onResume`: back from there with the switch still off. Android 13+ locks it for an app installed from
 * a file until the user lifts that once, and says so only with a greyed-out switch.
 */
fun Activity.explainGreyedOut(): Boolean {
    if (!sentToAccess) return false
    sentToAccess = false
    if (Permission.NOTIFICATION_ACCESS.granted(this)) return false
    if (BuildConfig.FROM_PLAY || Build.VERSION.SDK_INT < 33) return true
    AlertDialog.Builder(this).setTitle(R.string.setup_greyed_title).setMessage(R.string.setup_greyed_body)
        .setPositiveButton(R.string.setup_greyed_open) { _, _ -> val _ = runCatching { startActivity(Permission.appDetails(this)) } }
        .setNegativeButton(R.string.onboarding_not_now, null)
        .show()
    return true
}

/**
 * Android's own question. An app that did not come with the phone may link only what Android finds
 * by itself, and it finds a Mac already paired over Bluetooth.
 */
private fun Activity.linkMac() {
    if (Build.VERSION.SDK_INT < 33) return
    if (!BluetoothPair.granted(this)) return grant(Permission.BLUETOOTH_CONNECT)
    val mac = BluetoothPair.bondedMac(this, Store(this).activeMac?.name)
        ?: return Toast.makeText(this, R.string.setup_codes_pair_first, Toast.LENGTH_LONG).show()
    val request = AssociationRequest.Builder().setSingleDevice(true)
        .addDeviceFilter(BluetoothDeviceFilter.Builder().setAddress(mac).build()).build()
    val failed = { Toast.makeText(this, R.string.setup_codes_pair_first, Toast.LENGTH_LONG).show() }
    runCatching {
        getSystemService(CompanionDeviceManager::class.java).associate(request, mainExecutor, object : CompanionDeviceManager.Callback() {
            override fun onAssociationPending(intentSender: IntentSender) {
                @Suppress("DEPRECATION")
                runCatching { startIntentSenderForResult(intentSender, Permission.REQ_GRANT, null, 0, 0, 0) }.onFailure { failed() }
            }
            override fun onAssociationCreated(associationInfo: AssociationInfo) = NotificationRelay.trusted(this@linkMac)
            override fun onFailure(error: CharSequence?) = Unit      // the user said no, or closed it
        })
    }.onFailure { failed() }
}

/**
 * Asks for local network access when it is missing, at the moment the user pairs or connects:
 * Android 17 shows it as a list of devices to choose from. Granting it starts the link again
 * ([onPermissionsResult]).
 */
fun Activity.needsLocalNetwork(): Boolean {
    val p = Permission.LOCAL_NETWORK
    if (!p.applies || p.granted(this)) return false
    grant(p)
    return true
}

/**
 * The link thread dialled while the dialog was up, failed, and is waiting out its backoff. With
 * local network access in place, the next attempt should not wait for that.
 */
fun Activity.onPermissionsResult(permissions: Array<out String>, grantResults: IntArray) {
    val local = permissions.indexOf(Permission.LOCAL_NETWORK.runtime)
    if (local >= 0 && grantResults.getOrNull(local) == PackageManager.PERMISSION_GRANTED) LinkService.start(this)
    // Granting SMS access, wherever it was asked, is the opt-in: Messages turns on with it.
    val sms = permissions.indexOf(Permission.SMS.runtime)
    if (sms >= 0 && grantResults.getOrNull(sms) == PackageManager.PERMISSION_GRANTED) Store(this).sms = true
    val log = permissions.indexOf(Permission.CALL_LOG.runtime)
    if (log >= 0 && grantResults.getOrNull(log) == PackageManager.PERMISSION_GRANTED) Store(this).calls = true
    val contacts = Permission.CONTACTS.runtime in permissions
    if (sms >= 0 || contacts) SmsBridge.settingChanged()
    if (log >= 0 || contacts) CallBridge.settingChanged()
}

/**
 * One row per permission: Allow while it is missing, a check once it is granted. A tap on a
 * granted row opens its settings screen, where it can be revoked. [tick] changes whenever the
 * states may have (back from a dialog or a settings screen), so the rows are read again.
 */
fun GroupScope.permissionRows(permissions: List<Permission>, tick: Int) {
    for (permission in permissions) item { PermissionRow(permission, tick) }
}

@Composable
private fun PermissionRow(permission: Permission, tick: Int) {
    val activity = LocalActivity.current!!
    val stopped = remember(tick, permission) { permission.stopped(activity) }
    val granted = remember(tick, permission) { permission.granted(activity) && !stopped }
    val action = stringResource(if (stopped) R.string.permission_turn_on_again else R.string.permission_allow)
    SegmentRow(
        supportingContent = {
            Column {
                Text(stringResource(if (stopped) permission.stoppedRes else permission.noteRes))
                if (!granted) Text(action, color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.labelLarge)
            }
        },
        trailingContent = if (granted) {
            { Icon(painterResource(R.drawable.ic_step_done), stringResource(R.string.permission_granted), tint = LocalStatusColors.current.ok) }
        } else null,
        modifier = Modifier.semantics { role = Role.Button },
        onClick = {
            if (!permission.granted(activity)) activity.grant(permission)
            else {
                // Android's question closes by itself once it is answered with yes; the list shows the answer.
                val page = if (permission == Permission.BATTERY) Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS) else permission.settingsIntent(activity)
                if (!activity.openOutside(page)) { val _ = activity.openOutside(Permission.appDetails(activity)) }
            }
        },
    ) { Text(stringResource(permission.titleRes)) }
}
