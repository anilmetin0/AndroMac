// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

@file:Suppress("DEPRECATION")      // CallEndpoint, its successor, needs Android 14; this works on every version

package dev.andromac.feature

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioManager
import android.os.Build
import android.telecom.Call
import android.telecom.CallAudioState
import android.telecom.InCallService
import android.telecom.TelecomManager
import androidx.annotation.RequiresApi
import dev.andromac.core.Link
import dev.andromac.core.Protocol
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

    override fun onCallAudioStateChanged(state: CallAudioState?) = report(this)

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

        private fun report(context: Context) {
            if (Build.VERSION.SDK_INT < 31) return
            val state = active?.callAudioState
            Link.send(Protocol.callAudio(allowed(context), state?.let { active?.routes(it) }.orEmpty(), state?.isMuted == true))
        }

        /** When the link comes up: whether the Mac may, and the call under way. */
        fun linked(context: Context) = report(context)

        /** Without a route or `muted` the Mac asks how things are, after changing the permission. */
        fun control(context: Context, msg: JSONObject) {
            if (msg.has("mac")) return onMac(context, msg.optString("mac"))
            if (!msg.has("route") && !msg.has("muted")) return report(context)
            active?.let { it.mainExecutor.execute { it.control(msg) } }
        }

        /** While the call is on the Mac: the phone's own call volume, and whether the user is muted there. */
        private var lent: Pair<Int, Boolean>? = null

        private fun onMac(context: Context, how: String) {
            if (how == "off") return takeBack(context)
            val audio = context.getSystemService(AudioManager::class.java)
            val volume = lent?.first ?: audio.getStreamVolume(AudioManager.STREAM_VOICE_CALL)
            // Muted on the phone, which the Mac may not know: whoever is muted stays so there, until they press it.
            val silenced = lent == null && audio.isMicrophoneMute
            lent = volume to (silenced || how == "muted")
            if (silenced) Link.send(JSONObject().put("t", Protocol.T_CALL_AUDIO).put("mac", "muted"))
        }

        /**
         * The program that carries the sound gives the microphone and the volume back itself (CallLine.java),
         * but Android ends it together with adb, when the Wi-Fi goes for one. This does the same once more.
         */
        fun takeBack(context: Context) {
            val (volume, muted) = lent ?: return
            lent = null
            val audio = context.getSystemService(AudioManager::class.java)
            audio.isMicrophoneMute = muted && audio.mode == AudioManager.MODE_IN_CALL
            val call = AudioManager.STREAM_VOICE_CALL
            if (audio.getStreamVolume(call) == audio.getStreamMinVolume(call)) audio.setStreamVolume(call, volume, 0)
        }
    }
}
