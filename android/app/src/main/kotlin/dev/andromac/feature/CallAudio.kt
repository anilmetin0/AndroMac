// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

@file:Suppress("DEPRECATION")      // CallEndpoint, its successor, needs Android 14; this works on every version

package dev.andromac.feature

import android.annotation.SuppressLint
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHeadset
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioManager
import android.os.Build
import android.os.SystemClock
import android.telecom.Call
import android.telecom.CallAudioState
import android.telecom.InCallService
import android.telecom.TelecomManager
import androidx.annotation.RequiresApi
import dev.andromac.core.Link
import dev.andromac.core.Protocol
import dev.andromac.core.Store
import org.json.JSONObject

/**
 * Where a call on the phone is heard, for the Mac to show and change (PROTOCOL §5 `call_audio`).
 * Android binds this only during a call, and only with MANAGE_ONGOING_CALLS, which the user gives
 * from the Mac ([allowed]). It looks at the sound alone: never at who is calling.
 */
class CallAudio : InCallService() {

    override fun onCallAdded(call: Call?) {
        active = this
        report(this)
    }

    override fun onCallRemoved(call: Call?) {
        if (!calls.isNullOrEmpty()) return
        active = null
        report(this)
    }

    override fun onDestroy() {
        if (active === this) { active = null; report(this) }
        super.onDestroy()
    }

    override fun onCallAudioStateChanged(state: CallAudioState?) {
        val before = macChosen
        macChosen = state != null && isMac(state)
        // The user chose the phone or its speaker in the call screen, as they would to leave their headphones.
        val left = before && !macChosen && lent != null && SystemClock.elapsedRealtime() - shown > 3_000
        report(this, if (left) "phone" else null)
    }

    /** The call screen shows the Mac as the Bluetooth device in use. */
    private var macChosen = false
    /** When the Mac was put there: Android may take it away once more as it finds no sound coming from there. */
    private var shown = 0L

    @SuppressLint("MissingPermission")
    private fun isMac(state: CallAudioState) = state.route == CallAudioState.ROUTE_BLUETOOTH &&
        (state.activeBluetoothDevice ?: state.supportedBluetoothDevices.singleOrNull())?.address == mac()

    private fun mac() = BluetoothPair.bondedMac(this, Store(this).activeMac?.name)

    /** The call is on the Mac, and the call screen says so, as it would of headphones. */
    private fun showMac() {
        if (macChosen || lent == null) return
        val mac = mac() ?: return
        callAudioState?.supportedBluetoothDevices?.firstOrNull { it.address == mac }?.let {
            shown = SystemClock.elapsedRealtime()
            requestBluetoothAudio(it)
        }
    }

    private fun showPhone() { if (macChosen) setAudioRoute(CallAudioState.ROUTE_WIRED_OR_EARPIECE) }

    private fun control(msg: JSONObject) {
        if (msg.has("muted")) return setMuted(msg.optBoolean("muted"))
        when (val route = msg.optString("route")) {
            PHONE -> setAudioRoute(CallAudioState.ROUTE_WIRED_OR_EARPIECE)
            SPEAKER -> setAudioRoute(CallAudioState.ROUTE_SPEAKER)
            else -> callAudioState?.supportedBluetoothDevices?.withIndex()
                ?.firstOrNull { "$BLUETOOTH${it.index}" == route }?.let { requestBluetoothAudio(it.value) }
        }
    }

    @SuppressLint("MissingPermission")   // without Nearby devices the headphones have no name
    private fun routes(state: CallAudioState): List<Protocol.CallRoute> {
        val headphones = state.supportedBluetoothDevices.toList()
        return buildList {
            if (state.supportedRouteMask and CallAudioState.ROUTE_WIRED_OR_EARPIECE != 0) {
                add(Protocol.CallRoute(PHONE, on = state.route and CallAudioState.ROUTE_WIRED_OR_EARPIECE != 0))
            }
            if (state.supportedRouteMask and CallAudioState.ROUTE_SPEAKER != 0) {
                add(Protocol.CallRoute(SPEAKER, on = state.route == CallAudioState.ROUTE_SPEAKER))
            }
            headphones.forEachIndexed { index, device ->
                val name = runCatching { (if (Build.VERSION.SDK_INT >= 30) device.alias else null) ?: device.name }.getOrNull()
                val on = state.route == CallAudioState.ROUTE_BLUETOOTH && (device == state.activeBluetoothDevice || headphones.size == 1)
                add(Protocol.CallRoute("$BLUETOOTH$index", name, on))
            }
        }
    }

    companion object {
        private const val PHONE = "phone"
        private const val SPEAKER = "speaker"
        private const val BLUETOOTH = "bluetooth"

        @Volatile private var active: CallAudio? = null

        @RequiresApi(31)
        private fun allowed(context: Context): Boolean =
            context.getSystemService(TelecomManager::class.java)?.hasManageOngoingCallsPermission() == true

        private fun report(context: Context, mac: String? = null) {
            if (Build.VERSION.SDK_INT < 31) return
            val state = active?.callAudioState
            val message = Protocol.callAudio(allowed(context), state?.let { active?.routes(it) }.orEmpty(), state?.isMuted == true)
            Link.send(if (mac != null) message.put("mac", mac) else message)
        }

        /** When the link comes up: whether the Mac may, and the call under way. */
        fun linked(context: Context) {
            report(context)
            if (Build.VERSION.SDK_INT < 33 || button != null) return      // the Mac takes a call from Android 13 on
            button = BluetoothButton(context.applicationContext).also { it.start() }
        }

        fun unlinked(context: Context) {
            takeBack(context)
            if (Build.VERSION.SDK_INT >= 33) button?.stop()
            button = null
        }

        private var button: BluetoothButton? = null

        /**
         * Bluetooth pressed in the phone's call screen, with the Mac as the device. macOS 26 and later turn that
         * sound away, and the Mac's app is not told; here Android says that it is trying. It also tries by itself
         * as a call begins, which is no wish of the user's.
         */
        @RequiresApi(33)
        private class BluetoothButton(private val context: Context) : BroadcastReceiver(), AudioManager.OnModeChangedListener {
            private val audio = context.getSystemService(AudioManager::class.java)
            /** Since when a call is under way. */
            private var since = SystemClock.elapsedRealtime()

            fun start() {
                audio.addOnModeChangedListener(context.mainExecutor, this)
                // Exported, as in BluetoothPair: only the system may send this one.
                context.registerReceiver(this, IntentFilter(BluetoothHeadset.ACTION_AUDIO_STATE_CHANGED), Context.RECEIVER_EXPORTED)
            }

            fun stop() {
                audio.removeOnModeChangedListener(this)
                context.unregisterReceiver(this)
            }

            override fun onModeChanged(mode: Int) { since = SystemClock.elapsedRealtime() }

            override fun onReceive(c: Context, i: Intent) {
                if (i.getIntExtra(BluetoothHeadset.EXTRA_STATE, 0) != BluetoothHeadset.STATE_AUDIO_CONNECTING) return
                if (audio.mode != AudioManager.MODE_IN_CALL || SystemClock.elapsedRealtime() - since < 1_000 || lent != null) return
                val device = i.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java) ?: return
                if (device.address == BluetoothPair.bondedMac(context, Store(context).activeMac?.name)) report(context, "wanted")
            }
        }

        /** Without a route or `muted` the Mac asks how things are, after changing the permission. */
        fun control(context: Context, msg: JSONObject) {
            if (msg.has("mac")) return onMac(context, msg.optString("mac"), starts = msg.optBoolean("start"))
            if (!msg.has("route") && !msg.has("muted")) return report(context)
            active?.let { it.mainExecutor.execute { it.control(msg) } }
        }

        /** While the call is on the Mac: the phone's own call volume, and whether the user is muted there. */
        private var lent: Pair<Int, Boolean>? = null

        private fun onMac(context: Context, how: String, starts: Boolean) {
            if (how == "off") return takeBack(context)
            val audio = context.getSystemService(AudioManager::class.java)
            // A call in WhatsApp, say, stays here, and its microphone as it is.
            // One just answered on the Mac may still be ringing here.
            if (audio.mode == AudioManager.MODE_IN_COMMUNICATION || audio.mode != AudioManager.MODE_IN_CALL && !starts) return
            val volume = lent?.first ?: audio.getStreamVolume(AudioManager.STREAM_VOICE_CALL).coerceAtLeast(1)
            // Muted on the phone, which the Mac may not know: whoever is muted stays so there, until they press it.
            // Later in the call it is the Mac's program that keeps this microphone off.
            val silenced = starts && audio.isMicrophoneMute
            lent = volume to (silenced || how == "muted")
            if (!starts) active?.let { it.mainExecutor.execute { it.showMac() } }
            if (silenced) Link.send(JSONObject().put("t", Protocol.T_CALL_AUDIO).put("mac", "muted"))
        }

        /**
         * The program that carries the sound gives the microphone and the volume back itself (CallLine.java),
         * but Android ends it together with adb, when the Wi-Fi goes for one. This does the same once more.
         */
        fun takeBack(context: Context) {
            val (volume, muted) = lent ?: return
            lent = null
            active?.let { it.mainExecutor.execute { it.showPhone() } }
            val audio = context.getSystemService(AudioManager::class.java)
            val call = AudioManager.STREAM_VOICE_CALL
            if (audio.isStreamMute(call) || audio.getStreamVolume(call) == audio.getStreamMinVolume(call)) audio.setStreamVolume(call, volume, 0)
            // Last: with the volume back too, a program that still runs knows that the call is the phone's again.
            if (audio.mode != AudioManager.MODE_IN_COMMUNICATION) audio.isMicrophoneMute = muted && audio.mode == AudioManager.MODE_IN_CALL
        }
    }
}
