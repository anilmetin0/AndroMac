// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.feature

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import org.json.JSONObject
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.Store

/**
 * Battery state. The ACTION_BATTERY_CHANGED broadcast fires often; per PROTOCOL §6.2 we
 * send only on a 1% level change OR a charging-state change, and at most once every 60 s.
 * There is no separate timer — we piggyback on the broadcast the system already emits.
 *
 * With the screen off a plain level change is not sent on its own: it is held and goes out
 * with the next `pong` (the Mac's ping has already woken the radio) or when the screen comes
 * on. A dropping battery then costs no radio wake-up of its own; the Mac sees it at most one
 * ping interval (240 s) late. A charging change is still sent at once, since it is what the
 * user just did.
 */
class BatteryReporter(context: Context, private val store: Store) {

    /** Not the service itself: [active] is static. */
    private val appContext = context.applicationContext
    private var receiver: BroadcastReceiver? = null
    private var lastLevel = -1
    private var lastCharging: Boolean? = null
    private var lastFull = false
    private var lastSentAt = 0L
    private var held: JSONObject? = null
    private val power = appContext.getSystemService(PowerManager::class.java)
    private val batteryManager = appContext.getSystemService(BatteryManager::class.java)

    /** When the link comes up. */
    @Synchronized
    fun start() {
        active = this
        register()
    }

    /** When the link drops. */
    @Synchronized
    fun stop() {
        if (active === this) active = null
        unregister()
    }

    @Synchronized
    private fun applySetting() = if (store.syncBattery) register() else unregister()

    private fun register() {
        if (!store.syncBattery || receiver != null) return
        val r = object : BroadcastReceiver() {
            override fun onReceive(ctx: Context, intent: Intent) = report(intent)
        }
        receiver = r
        // registerReceiver returns the sticky intent immediately, so the first report is free.
        val sticky = appContext.registerReceiver(r, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        sticky?.let(::report)
    }

    private fun unregister() {
        receiver?.let { val _ = runCatching { appContext.unregisterReceiver(it) } }
        receiver = null
        lastLevel = -1
        lastCharging = null
        lastFull = false
        held = null
    }

    /** Send the held report, if any. Called on the link thread (ping) and the main thread (screen on). */
    @Synchronized
    fun flush() {
        val msg = held ?: return
        if (Link.send(msg)) held = null
    }

    @Synchronized
    private fun report(intent: Intent) {
        val raw = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
        val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
        if (raw < 0 || scale <= 0) return
        val level = raw * 100 / scale

        val statusCode = intent.getIntExtra(BatteryManager.EXTRA_STATUS, BatteryManager.BATTERY_STATUS_UNKNOWN)
        val charging = statusCode == BatteryManager.BATTERY_STATUS_CHARGING ||
            statusCode == BatteryManager.BATTERY_STATUS_FULL

        val now = System.currentTimeMillis()
        val levelChanged = level != lastLevel
        val full = statusCode == BatteryManager.BATTERY_STATUS_FULL || (charging && level == 100)
        val chargeChanged = charging != lastCharging || (full && !lastFull)
        if (!levelChanged && !chargeChanged) return
        if (!chargeChanged && now - lastSentAt < MIN_INTERVAL_MS) return

        val tempTenths = intent.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE)
        val temp = if (tempTenths == Int.MIN_VALUE) null else tempTenths / 10.0

        // Android's own estimates: until full while it charges, until empty otherwise. Negative or
        // null until it has watched the battery for a while.
        val leftMs = when {
            full -> null
            charging -> batteryManager.computeChargeTimeRemaining()
            Build.VERSION.SDK_INT >= 31 -> power.batteryDischargePrediction?.toMillis()
            else -> null
        }
        val minutesLeft = leftMs?.let { it / 60_000 }?.takeIf { it in 1..Protocol.MAX_MINUTES_LEFT }?.toInt()
        val cycles = if (Build.VERSION.SDK_INT >= 34) intent.getIntExtra(BatteryManager.EXTRA_CYCLE_COUNT, 0).takeIf { it > 0 } else null
        val msg = Protocol.battery(level, charging, statusName(statusCode), temp, minutesLeft, cycles)
        if (!chargeChanged && !power.isInteractive && Link.isConnected) {
            held = msg                       // newest wins; see the class comment
            lastLevel = level
            return
        }
        val ok = Link.send(msg)
        if (ok) {
            held = null
            lastLevel = level
            lastCharging = charging
            lastFull = full
            lastSentAt = now
        }
    }

    private fun statusName(code: Int) = when (code) {
        BatteryManager.BATTERY_STATUS_CHARGING -> "charging"
        BatteryManager.BATTERY_STATUS_DISCHARGING -> "discharging"
        BatteryManager.BATTERY_STATUS_FULL -> "full"
        BatteryManager.BATTERY_STATUS_NOT_CHARGING -> "not_charging"
        else -> "unknown"
    }

    companion object {
        private const val MIN_INTERVAL_MS = 60_000L

        /** The switches have no handle on the link; this is how they find the live reporter. */
        @Volatile
        private var active: BatteryReporter? = null

        /** Battery sync was turned on or off: apply it to a live link now. */
        fun settingChanged() { active?.applySetting() }
    }
}
