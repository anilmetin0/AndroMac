// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import org.json.JSONArray
import org.json.JSONObject
import java.text.NumberFormat
import java.util.Locale
import kotlin.io.encoding.Base64
import kotlin.math.abs

/** The docs/PROTOCOL.md §5 message builders. Unknown types are dropped silently by the caller. */
object Protocol {
    const val VERSION = 3

    /** PROTOCOL §1: the UDP port the phone listens on for the Mac's "I am up" knock. */
    const val KNOCK_PORT = 47391
    const val KNOCK = "andromac-knock"

    const val T_MAC_ADDRESSES = "mac_addresses"
    const val T_REMOTE = "remote"
    const val T_DISCONNECT = "disconnect"
    /** This Mac does not know this phone, or no longer (PROTOCOL §3). */
    const val T_UNPAIRED = "unpaired"
    const val T_MAC_SYSTEM = "mac_system"
    const val T_MAC_CONTROL = "mac_control"
    const val T_MAC_BATTERY = "mac_battery"
    const val T_HELLO = "hello"
    const val T_BATTERY = "battery"
    const val T_CLIPBOARD = "clipboard"
    const val T_NOTIFICATION = "notification"
    const val T_NOTIFICATION_REMOVE = "notification_remove"
    const val T_NOTIFICATION_DISMISS = "notification_dismiss"
    const val T_LIVE = "live"
    const val T_LIVE_REMOVE = "live_remove"
    const val T_NOTIFICATION_ACTION = "notification_action"
    const val T_APP_MODES = "app_modes"
    const val T_APP_MODE = "app_mode"
    const val T_ICON_REQUEST = "icon_request"
    const val T_APPS_REQUEST = "apps_request"
    const val T_ADB_PROOF = "adb_proof"
    const val T_LAUNCHER_APPS = "launcher_apps"
    const val T_APP_ICON = "app_icon"
    const val T_PING = "ping"
    /** The Mac is about to sleep (PROTOCOL §5). */
    const val T_SLEEP = "sleep"
    const val T_PONG = "pong"
    /** The auto-connect switch, one setting on both sides (PROTOCOL §3). */
    const val T_AUTO_CONNECT = "auto_connect"
    /** The Beta versions switch, moved on the other side (PROTOCOL §5). */
    const val T_UPDATE_CHANNEL = "update_channel"
    const val T_SETTINGS = "settings"
    /** Either side, when its user taps Update on the other side's older version. */
    const val T_UPDATE_NOW = "update_now"
    const val T_FIND_PHONE = "find_phone"
    const val T_MIRROR = "mirror"
    const val T_MEDIA = "media"
    const val T_MEDIA_CONTROL = "media_control"
    const val T_FILE_OFFER = "file_offer"
    const val T_FILE_ACCEPT = "file_accept"
    const val T_FILE_REJECT = "file_reject"
    const val T_FILE_CHUNK = "file_chunk"
    const val T_FILE_ACK = "file_ack"
    const val T_FILE_DONE = "file_done"
    const val T_FILE_RESULT = "file_result"
    const val T_FILE_CANCEL = "file_cancel"
    const val T_SYSTEM = "system"
    const val T_SYSTEM_CONTROL = "system_control"
    const val T_CLIPBOARD_REQUEST = "clipboard_request"
    const val T_BT_PAIR = "bt_pair"
    const val T_BT_PAIR_RESULT = "bt_pair_result"
    const val T_SMS_REQUEST = "sms_request"
    const val T_SMS_THREADS = "sms_threads"
    const val T_SMS_MESSAGES = "sms_messages"
    const val T_SMS_SEND = "sms_send"
    const val T_SMS_SENT = "sms_sent"
    const val T_SMS_CHANGED = "sms_changed"
    const val T_CALLS_REQUEST = "calls_request"
    const val T_CALL_LOG = "call_log"
    const val T_CONTACTS = "contacts"
    const val T_CALLS_CHANGED = "calls_changed"
    /** Both ways: where a call on the phone is heard, and the Mac changing it. */
    const val T_CALL_AUDIO = "call_audio"
    /** The Mac asks for the phone's half of a problem report the user is saving. */
    const val T_REPORT = "report"

    /** File transfer (PROTOCOL §5): one chunk per frame, 512 KiB raw is ~683 KiB as base64, under the 1 MiB frame cap. */
    const val FILE_CHUNK = 512 * 1024

    /** How many chunks may be unacked at once (PROTOCOL §5 step 3): 4 MiB in flight. */
    const val FILE_WINDOW = 8
    const val MAX_FILE_SIZE = 4L shl 30

    /** Upper bound on a clipboard payload. Anything longer is truncated — it must stay below the 1 MiB frame limit. */
    const val MAX_CLIPBOARD = 64 * 1024

    /**
     * Notification field limits from PROTOCOL §5, "Limits on incoming data". The receiver
     * truncates to these anyway, so clamping here keeps a long `EXTRA_BIG_TEXT` body off the radio
     * instead of sending kilobytes the Mac will only discard.
     */
    const val MAX_NOTIFICATION_TEXT = 2048
    const val MAX_NOTIFICATION_ID = 256

    /** What the phone is, for its page on the Mac: maker and model, Android version, security update, wallpaper [colors]. */
    data class Device(val maker: String, val model: String, val os: String, val patch: String, val colors: List<Int> = emptyList()) {
        fun json() = JSONObject()
            .put("model", if (model.startsWith(maker, ignoreCase = true)) model else "${maker.replaceFirstChar(Char::uppercaseChar)} $model")
            .put("os", os)
            .put("patch", patch)
            .apply { if (colors.isNotEmpty()) put("colors", JSONArray(colors.map { "#%06X".format(java.util.Locale.ROOT, it and 0xFFFFFF) })) }
    }

    /** [connect]: the user tapped Connect, which lets the phone in even where the Mac paused it. */
    /** The shared secret in the Mac's `hello`: 32 bytes, or nothing. */
    fun readSecret(hello: JSONObject): ByteArray? =
        runCatching { Base64.decode(hello.optString("secret")) }.getOrNull()?.takeIf { it.size == 32 }

    fun hello(name: String, app: String, device: Device, autoConnect: Boolean, autoConnectChanged: Long, connect: Boolean, play: Boolean) = JSONObject()
        .put("t", T_HELLO)
        .put("name", name)
        .put("platform", "android")
        .put("proto", VERSION)
        .put("app", app)
        .put("device", device.json())
        .put("auto_connect", JSONObject().put("on", autoConnect).put("ts", autoConnectChanged))
        .apply { if (connect) put("connect", true) }
        // Google Play updates that copy by itself, often days after GitHub has the version.
        .apply { if (play) put("store", "play") }
        .put(
            "caps",
            JSONArray(
                listOfNotNull(
                    "battery", "clipboard", "notification", "find_phone", "media", "file", "system",
                    "debugging", "bt_pair", "sms".takeUnless { play }, "calls".takeUnless { play }, "apps", "live", "disconnect", "report", "adb_plain",
                )
            ),
        )

    data class MacAddresses(val port: Int, val addresses: List<String>) {
        fun json() = JSONObject()
            .put("t", T_MAC_ADDRESSES)
            .put("port", port)
            .put("addresses", JSONArray(addresses))
    }

    /** Where the Mac is found from another network (PROTOCOL §7); [id] null while that is off there. */
    data class Remote(val id: String?, val relay: String?) {
        fun json() = JSONObject().put("t", T_REMOTE).put("id", id).put("relay", relay)
    }

    /** Null for a message that is not understood: what was known stays. */
    fun readRemote(message: JSONObject): Remote? {
        if (message.opt("t") != T_REMOTE) return null
        val id = message.optString("id").ifEmpty { return Remote(null, null) }
        if (!REMOTE_ID.matches(id)) return null
        val relay = message.optString("relay").takeIf { it.length <= 255 && it.startsWith("https://") }
        return Remote(id, relay)
    }

    private val REMOTE_ID = Regex("[0-9a-f]{64}")

    fun readMacAddresses(message: JSONObject): MacAddresses? {
        if (message.opt("t") != T_MAC_ADDRESSES) return null
        val port = (message.opt("port") as? Number)?.toDouble() ?: return null
        if (port !in 1.0..65535.0 || port != port.toInt().toDouble()) return null
        val addresses = message.optJSONArray("addresses") ?: return null
        val hosts = (0 until addresses.length()).map { i ->
            val host = addresses.opt(i) as? String ?: return null
            NetworkInfo.reachableAddress(host) ?: return null
        }
        return MacAddresses(port.toInt(), hosts.distinctBy { it.second }.map { it.first })
    }

    /** What the Mac looks like, for its picture. A Mac that does not say has a notch, as most in use do. */
    enum class MacShape {
        ISLAND, NOTCH, AIR, NEO, LAPTOP, WEDGE, IMAC, MINI, FLAT, STUDIO, TOWER, DISPLAY;

        companion object {
            fun of(name: String?) = entries.firstOrNull { it.name.lowercase(Locale.ROOT) == name } ?: NOTCH
        }
    }

    /** [minutesLeft] runs until full while it charges, until empty otherwise; null without an estimate. */
    data class MacBattery(val level: Int, val charging: Boolean, val onAC: Boolean, val minutesLeft: Int? = null) {
        fun json() = JSONObject()
            .put("t", T_MAC_BATTERY)
            .put("level", level)
            .put("charging", charging)
            .put("on_ac", onAC)
            .apply { if (minutesLeft != null) put("minutes_left", minutesLeft) }

        /** [ago] ms later, with what is left of the estimate; none once it has run out, as nobody knows what came after. */
        fun aged(ago: Long) = copy(minutesLeft = minutesLeft?.let { it - maxOf(0, ago) / 60_000 }?.takeIf { it > 0 }?.toInt())

        fun label(name: String?, locale: Locale, chargingLabel: String, pluggedInLabel: String): String {
            val percent = NumberFormat.getPercentInstance(locale).format(level / 100.0)
            val power = when {
                charging -> chargingLabel
                onAC -> pluggedInLabel
                else -> null
            }
            return listOfNotNull(name, percent, power).joinToString(" · ")
        }
    }

    /** Two weeks: no phone or laptop lasts longer, so more than that is a broken estimate. */
    const val MAX_MINUTES_LEFT = 20_160

    fun readMacBattery(message: JSONObject): MacBattery? {
        if (message.opt("t") != T_MAC_BATTERY) return null
        val level = (message.opt("level") as? Number)?.toDouble() ?: return null
        if (level !in 0.0..100.0 || level != level.toInt().toDouble()) return null
        val charging = message.opt("charging") as? Boolean ?: return null
        val onAC = message.opt("on_ac") as? Boolean ?: return null
        return MacBattery(level.toInt(), charging, onAC, message.optInt("minutes_left", -1).takeIf { it in 1..MAX_MINUTES_LEFT })
    }

    /** What the phone may control on the Mac. [volume] is null for an output without one (HDMI). */
    data class MacSystem(
        val allowed: Boolean, val pointer: Boolean, val volume: Int?, val muted: Boolean, val track: MacTrack?,
        /** The player's buttons work from here; or [ask], they do once someone at the Mac allows it. */
        val player: Boolean, val ask: Boolean,
        /** The trackpad is switched on there and waits for macOS's own permission. */
        val pointerAsk: Boolean = false,
        /** Its display and lock buttons work. An AndroMac from the Mac App Store may do neither. */
        val lock: Boolean = true,
    ) {
        /** The part a widget shows: the same at every volume and every second of the song. */
        val song: MacSong? get() = track?.takeIf { allowed }?.let { MacSong(it.title, it.artist, it.playing, player) }
    }

    data class MacSong(val title: String, val artist: String, val playing: Boolean, val buttons: Boolean)

    /** What Music or Spotify plays on the Mac. [place] only when the Mac can read it, and then it can also move it. */
    data class MacTrack(
        val title: String, val artist: String, val playing: Boolean, val place: Place? = null,
        /** The cover, a small JPEG that comes once for each song. */
        val art: ByteArray? = null,
        /** How the player goes on after this song; null from a Mac that does not say. */
        val order: Order? = null,
    ) {
        data class Order(val shuffle: Boolean, val repeat: Repeat)
        enum class Repeat { OFF, ALL, ONE }

        fun sameSong(other: MacTrack) = title == other.title && artist == other.artist

        /** Nothing new to show: [next] is this song going on as it was, give or take the time the message took. */
        fun goesOn(next: MacTrack, now: Long = clock()) =
            sameSong(next) && playing == next.playing && art === next.art && order == next.order && place?.dur == next.place?.dur &&
                kotlin.math.abs((position(now) ?: 0.0) - (next.position(now) ?: 0.0)) < 1.5

        /** [pos] of [dur] seconds at [at] on this phone's clock; from there the phone counts on by itself. */
        data class Place(val pos: Double, val dur: Double, val at: Long)

        fun position(now: Long = clock()): Double? =
            place?.run { if (playing) (pos + (now - at) / 1000.0).coerceAtMost(dur) else pos }

        fun toggled(now: Long = clock()) = copy(playing = !playing, place = place?.copy(pos = position(now)!!, at = now))
        /** What a press on [key] will most likely make of it; the Mac's own report replaces it. */
        fun pressed(key: String) = when (key) {
            "play" -> toggled()
            "shuffle" -> copy(order = order?.copy(shuffle = !order.shuffle))
            "repeat" -> copy(order = order?.copy(repeat = Repeat.entries[(order.repeat.ordinal + 1) % Repeat.entries.size]))
            else -> this
        }
        fun movedTo(pos: Double, now: Long = clock()) = copy(place = place?.copy(pos = pos, at = now))
    }

    private fun clock() = System.nanoTime() / 1_000_000

    /** 32 KiB as base64 (PROTOCOL §5 `mac_system`). */
    private const val MAC_ART_MAX = NotificationImage.MAX_BASE64

    fun readMacSystem(message: JSONObject, now: Long = clock()) = MacSystem(
        allowed = message.optBoolean("allowed"),
        pointer = message.optBoolean("pointer"),
        volume = message.optInt("volume", -1).takeIf { it in 0..100 },
        muted = message.optBoolean("muted"),
        track = message.optJSONObject("track")?.let {
            val pos = it.optDouble("pos")
            val dur = it.optDouble("dur")
            MacTrack(
                it.optString("title").take(200), it.optString("artist").take(200), it.optBoolean("playing"),
                if (pos in 0.0..86_400.0 && dur in 1.0..86_400.0) MacTrack.Place(pos.coerceAtMost(dur), dur, now) else null,
                it.optString("art").takeIf { art -> art.length in 1..MAC_ART_MAX }?.let { art -> runCatching { java.util.Base64.getDecoder().decode(art) }.getOrNull() },
                MacTrack.Repeat.entries.find { mode -> mode.name.lowercase() == it.optString("repeat") }?.let { mode -> MacTrack.Order(it.optBoolean("shuffle"), mode) },
            )
        }?.takeIf { it.title.isNotEmpty() },
        // A Mac from before this field took the buttons as media keys, with the trackpad.
        player = message.optBoolean("player", message.optBoolean("pointer")),
        ask = message.optBoolean("ask"),
        pointerAsk = message.optBoolean("pointer_ask"),
        lock = message.optBoolean("lock", true),
    )

    fun macControl(cmd: String) = JSONObject().put("t", T_MAC_CONTROL).put("cmd", cmd)

    fun autoConnect(on: Boolean, changed: Long) = JSONObject()
        .put("t", T_AUTO_CONNECT)
        .put("on", on)
        .put("ts", changed)

    fun updateChannel(beta: Boolean) = JSONObject()
        .put("t", T_UPDATE_CHANNEL)
        .put("nightly", beta)

    fun settings(states: Map<SharedSetting, SettingState>) = JSONObject()
        .put("t", T_SETTINGS)
        .apply { states.forEach { (setting, state) -> put(setting.wire, state.json()) } }

    fun battery(level: Int, charging: Boolean, status: String, tempC: Double?, minutesLeft: Int?, cycles: Int?) = JSONObject()
        .put("t", T_BATTERY)
        .put("level", level)
        .put("charging", charging)
        .put("status", status)
        .apply { if (tempC != null) put("temp", tempC) }
        .apply { if (minutesLeft != null) put("minutes_left", minutesLeft) }
        .apply { if (cycles != null) put("cycles", cycles) }
        .put("ts", System.currentTimeMillis())

    /** Ringer and media volume, plus whether Do Not Disturb access lets the Mac silence the phone. */
    data class SystemState(
        val ringer: String,
        val volume: Int,
        val volumeMax: Int,
        val canSilence: Boolean,
        val wirelessDebugging: Boolean,
        val streams: Map<String, Pair<Int, Int>> = emptyMap(),
        /** When the phone was last unlocked, in seconds since 1970; at most an hour old, null while unknown. */
        val unlocked: Long? = null,
        /** Do Not Disturb, by whatever turned it on: the user, a schedule or a mode. */
        val dnd: Boolean = false,
        /** The next alarm any app has set, in seconds since 1970. */
        val nextAlarm: Long? = null,
        /** Android's number for the home screen picture, another one after each change. */
        val wallpaper: Int? = null,
        /** Whether this app may turn Wireless debugging on when the Mac asks; null where it never can or need not. */
        val debuggingSwitch: Boolean? = null,
    ) {
        fun json() = JSONObject()
            .put("t", T_SYSTEM)
            .put("unlocked", unlocked)
            .put("ringer", ringer)
            .put("volume", volume)
            .put("volume_max", volumeMax)
            .put("can_silence", canSilence)
            .put("wireless_debugging", wirelessDebugging)
            .put("dnd", dnd)
            .put("next_alarm", nextAlarm)
            .put("wallpaper", wallpaper)
            .put("debugging_switch", debuggingSwitch)
            .apply {
                if (streams.isNotEmpty()) put("streams", JSONObject().apply {
                    streams.forEach { (name, level) -> put(name, JSONArray().put(level.first).put(level.second)) }
                })
            }
    }

    /** [shared] is the share sheet: the user wants the text on the Mac now, so a link in it opens there. */
    class Clipboard(text: String, private val sensitive: Boolean = false, private val shared: Boolean = false) {
        private val clipped = text.take(MAX_CLIPBOARD)
        private val timestamp = System.currentTimeMillis()

        fun json(): ByteArray {
            // Use the platform encoder whenever a JSON string needs escaping.
            if (clipped.any { it < ' ' || it == '"' || it == '\\' }) {
                return JSONObject()
                    .put("t", T_CLIPBOARD)
                    .put("text", clipped)
                    .put("ts", timestamp)
                    .apply { if (sensitive) put("sensitive", true); if (shared) put("shared", true) }
                    .toString().toByteArray()
            }
            val marker = (if (sensitive) ",\"sensitive\":true" else "") + if (shared) ",\"shared\":true" else ""
            return "{\"t\":\"$T_CLIPBOARD\",\"text\":\"$clipped\",\"ts\":$timestamp$marker}".toByteArray()
        }
    }

    fun notification(
        id: String, app: String, pkg: String, title: String, text: String,
        silent: Boolean, redacted: Boolean, actions: List<Action>, image: Image? = null,
        phoneInUse: Boolean = false, call: Boolean = false, startsIn: Long? = null, earlier: List<String> = emptyList(),
    ) = JSONObject()
        .put("t", T_NOTIFICATION)
        .put("id", id.take(MAX_NOTIFICATION_ID))
        .put("app", app.take(MAX_NOTIFICATION_ID))
        .put("pkg", pkg.take(MAX_NOTIFICATION_ID))
        .put("title", title.take(MAX_NOTIFICATION_TEXT))
        .put("text", text.take(MAX_NOTIFICATION_TEXT))
        .put("silent", silent)
        .put("phoneInUse", phoneInUse)
        .apply { if (call) put("call", true) }
        .apply { if (earlier.isNotEmpty() && !redacted) put("earlier", JSONArray(earlier.map { it.take(MAX_NOTIFICATION_TEXT) })) }
        .put("starts_in", startsIn)
        .put("redacted", redacted)
        .put("actions", JSONArray(actions.map { it.json() }))
        .put("ts", System.currentTimeMillis())
        .let { Notification(it, if (redacted) null else image) }

    class Notification internal constructor(private val fields: JSONObject, private val image: Image?) {
        fun json(): ByteArray {
            val metadata = fields.toString()
            if (image == null || !image.valid) return metadata.toByteArray()
            // Only standard Base64 bypasses JSON quoting. All metadata uses the platform encoder.
            val header = metadata.dropLast(1) + ""","img_kind":${JSONObject.quote(image.kind)},"img":""""
            return withBase64(header.toByteArray(), image.bytes, image.bytes.size)
        }
    }

    /**
     * One notification action. When [reply] is true the Mac may show a text field; one that
     * [deletes] what the notification is about never becomes its first choice. [call] says what it
     * does to a call, so the Mac can draw it as the red or the green button.
     */
    data class Action(val title: String, val reply: Boolean, val deletes: Boolean = false, val call: CallButton? = null) {
        fun json(): JSONObject = JSONObject().put("title", title).put("reply", reply).apply {
            if (deletes) put("deletes", true)
            if (call != null) put("call", call.name.lowercase(Locale.ROOT))
        }
    }

    enum class CallButton { END, ANSWER }

    /** The notification's picture or avatar, already encoded (PROTOCOL §5 `img`, `img_kind`). */
    class Image(val bytes: ByteArray, val kind: String) {
        val valid: Boolean
            get() = bytes.isNotEmpty() && bytes.size <= NotificationImage.MAX_BYTES &&
                (kind == NotificationImage.PICTURE || kind == NotificationImage.AVATAR)
    }

    fun notificationRemove(id: String) = JSONObject()
        .put("t", T_NOTIFICATION_REMOVE)
        .put("id", id)

    /** `live` itself is [LiveActivity.json]. */
    fun liveRemove(id: String) = JSONObject().put("t", T_LIVE_REMOVE).put("id", id.take(MAX_NOTIFICATION_ID))

    /** The Mac asks when it sees a package it has no icon for; we send it once and the Mac caches it. */
    fun appIcon(pkg: String, png: ByteArray): ByteArray {
        val header = "{\"t\":\"$T_APP_ICON\",\"pkg\":${JSONObject.quote(pkg)},\"png\":\"".toByteArray()
        return withBase64(header, png, png.size)
    }

    class AppLabel(val pkg: String, val label: String) {
        internal val sortKey = label.lowercase()
        // Only the tier changes between pushes. Always let the platform quote both strings.
        internal val prefix by lazy {
            """{"pkg":${JSONObject.quote(pkg)},"label":${JSONObject.quote(label)},"mode":"""
        }
    }

    /** Every app the launcher shows, for the Mac's Apps page. The Mac sorts them. */
    fun launcherApps(apps: List<AppLabel>) = JSONObject()
        .put("t", T_LAUNCHER_APPS)
        .put("apps", JSONArray(apps.map { JSONObject().put("pkg", it.pkg).put("label", it.label) }))

    /** Capture the current tiers separately from the reusable, sorted app labels. */
    fun appModes(apps: List<AppLabel>, modes: Map<String, Int>, defaultMode: Int): ByteArray =
        buildString {
            append("""{"t":"$T_APP_MODES","apps":[""")
            apps.forEachIndexed { index, app ->
                if (index > 0) append(',')
                append(app.prefix).append(modes[app.pkg] ?: defaultMode).append('}')
            }
            append("]}")
        }.toByteArray(Charsets.UTF_8)

    /** Compare the state before attaching the once-per-track cover (PROTOCOL §6.10). */
    data class Media(
        val active: Boolean,
        val playing: Boolean = false,
        val title: String = "",
        val artist: String = "",
        val album: String = "",
        val app: String = "",
        val pkg: String = "",
        val actions: List<MediaAction> = emptyList(),
        val progress: Progress? = null,
        /** The player has a cover for this track; many hand it over a moment after the title. */
        val cover: Boolean = false,
    ) {
        /** Where the track was at [at], on the monotonic clock. The Mac counts on from there. */
        data class Progress(val position: Long, val duration: Long, val speed: Float, val seekable: Boolean, val at: Long) {
            /** Nothing the Mac could not have counted itself. */
            fun follows(previous: Progress, playing: Boolean): Boolean {
                val expected = previous.position + if (playing) ((at - previous.at) * previous.speed).toLong() else 0
                return duration == previous.duration && speed == previous.speed && seekable == previous.seekable &&
                    abs(position - minOf(expected, duration)) < JUMP_MS
            }
        }

        private fun repeats(previous: Media): Boolean {
            if (copy(progress = null) != previous.copy(progress = null)) return false
            return if (progress == null || previous.progress == null) progress == previous.progress
            else progress.follows(previous.progress, playing)
        }

        fun updateAfter(previous: Media?, artwork: () -> ByteArray?): MediaUpdate? {
            if (previous != null && repeats(previous)) return null
            val msg = JSONObject().put("t", T_MEDIA).put("active", active)
            if (!active) return MediaUpdate(msg, null)
            msg.put("playing", playing).put("title", title).put("artist", artist)
                .put("album", album).put("app", app).put("pkg", pkg)
            if (progress != null) msg.put("position", progress.position).put("duration", progress.duration)
                .put("speed", progress.speed.toDouble()).put("seek", progress.seekable)
            val changedTrack = previous == null || !previous.active || pkg != previous.pkg || title != previous.title ||
                artist != previous.artist || album != previous.album
            if (actions.isNotEmpty()) msg.put("actions", JSONArray(actions.map { a ->
                JSONObject().put("id", a.id).put("name", a.name).apply { if (a.icon != null) put("icon", a.icon) }
            }))
            return MediaUpdate(msg, if (changedTrack || cover && !previous.cover) artwork() else null)
        }
    }

    /** A position this far from the expected one is a seek, not a player's rounding. */
    private const val JUMP_MS = 1_500L

    class MediaUpdate internal constructor(private val fields: JSONObject, private val cover: ByteArray?) {
        fun json(): ByteArray {
            val metadata = fields.toString()
            if (cover == null) return metadata.toByteArray()
            // Quote all player text normally. Only the JPEG goes straight into the UTF-8 frame.
            val header = metadata.dropLast(1) + ""","art":""""
            return withBase64(header.toByteArray(), cover, cover.size)
        }
    }

    /** A player's own button: `id` goes back in `media_control`, `icon` is a base64 PNG. */
    data class MediaAction(val id: String, val name: String, val icon: String?)

    fun pong() = JSONObject().put("t", T_PONG)
    fun ping() = JSONObject().put("t", T_PING)

    /** [name]: the phone's Bluetooth name, so the Mac can tell it apart in its paired list. */
    fun btPairResult(state: String, name: String) = JSONObject()
        .put("t", T_BT_PAIR_RESULT)
        .put("state", state)
        .apply { if (name.isNotEmpty()) put("name", name.take(64)) }

    // --- messages, PROTOCOL §5 `sms_*`; the limits live in [Sms] ---

    /** With any [state] other than `ok` the list is empty. */
    fun smsThreads(state: String, threads: List<Sms.Thread> = emptyList()) = JSONObject()
        .put("t", T_SMS_THREADS)
        .put("state", state)
        .put("threads", JSONArray(
            threads.takeIf { state == Sms.STATE_OK }.orEmpty().take(Sms.MAX_THREADS).map {
                JSONObject()
                    .put("thread", it.thread)
                    .put("addr", it.addr)
                    .apply { if (!it.name.isNullOrEmpty()) put("name", it.name) }
                    .put("snippet", Sms.clip(it.snippet, Sms.MAX_SNIPPET))
                    .put("ts", it.ts)
                    .put("unread", it.unread)
            }
        ))

    /** [messages] oldest first, as the Mac shows them. */
    fun smsMessages(thread: Long, state: String, messages: List<Sms.Message> = emptyList()) = JSONObject()
        .put("t", T_SMS_MESSAGES)
        .put("thread", thread)
        .put("state", state)
        .put("messages", JSONArray(
            messages.takeIf { state == Sms.STATE_OK }.orEmpty().takeLast(Sms.MAX_MESSAGES).map {
                JSONObject()
                    .put("id", it.id)
                    .put("body", Sms.clip(it.body, Sms.MAX_BODY))
                    .put("ts", it.ts)
                    .put("out", it.out)
                    .put("status", it.status)
            }
        ))

    /** [reason] only when [ok] is false. */
    fun smsSent(id: String, ok: Boolean, reason: String? = null) = JSONObject()
        .put("t", T_SMS_SENT)
        .put("id", id.take(Sms.MAX_ID))
        .put("ok", ok)
        .apply { if (!ok) put("reason", reason ?: Sms.REASON_FAILED) }

    fun smsChanged() = JSONObject().put("t", T_SMS_CHANGED)

    // --- recent calls and contacts, PROTOCOL §5 `calls_*`; the limits live in [CallBook] ---

    /** Newest first. A withheld number is an empty `addr`. */
    fun callLog(state: String, calls: List<CallBook.Call> = emptyList()) = JSONObject()
        .put("t", T_CALL_LOG)
        .put("state", state)
        .put("calls", JSONArray(
            calls.takeIf { state == Sms.STATE_OK }.orEmpty().map {
                JSONObject()
                    .put("addr", it.number)
                    .apply { if (it.name != null) put("name", it.name) }
                    .put("ts", it.ts)
                    .put("secs", it.seconds)
                    .put("kind", it.kind)
            }
        ))

    /** In the phone's own order. */
    fun contacts(state: String, contacts: List<CallBook.Contact> = emptyList()) = JSONObject()
        .put("t", T_CONTACTS)
        .put("state", state)
        .put("contacts", JSONArray(
            contacts.takeIf { state == Sms.STATE_OK }.orEmpty().map { contact ->
                JSONObject()
                    .put("name", contact.name)
                    .apply { if (contact.starred) put("star", true) }
                    .put("numbers", JSONArray(contact.numbers.map { n ->
                        JSONObject().put("addr", n.number).apply { if (n.label != null) put("label", n.label) }
                    }))
            }
        ))

    fun callsChanged() = JSONObject().put("t", T_CALLS_CHANGED)

    /** One place a call can be heard. [name] only for headphones: the Mac names the phone's own itself. */
    class CallRoute(val id: String, val name: String? = null, val on: Boolean = false)

    /** Whether adb takes connections in the open here. Android 10 has no other wireless adb. [ports]: what adb's two properties for it say, null when they could not be read. */
    fun plainAdb(sdk: Int, ports: String?): Boolean = sdk < 30 || ports == null || ports.lines().any { (it.trim().toIntOrNull() ?: 0) > 0 }

    /**
     * Whether this Android leaves something to do for an app that may turn Wireless debugging on. Before version 11 there is no
     * such switch, and 17 turns it on again by itself on a trusted network. CVE-2026-0073: 14 to 16 without the [patch] of
     * May 2026 let anybody on the network in while it is on, so there only the user turns it on.
     */
    fun debuggingSwitch(sdk: Int, patch: String): Boolean = sdk in 30..33 || sdk in 34..36 && patch >= "2026-05-01"

    fun adbProof(proof: String, plain: Boolean) = JSONObject().put("t", T_ADB_PROOF).put("proof", proof).put("plain", plain)

    /** Without [routes] no call is under way. [allowed]: the user has let the Mac change them. */
    fun callAudio(allowed: Boolean, routes: List<CallRoute>, muted: Boolean) = JSONObject().put("t", T_CALL_AUDIO).put("allowed", allowed).apply {
        if (routes.isEmpty()) return@apply
        put("muted", muted)
        put("routes", JSONArray(routes.take(8).map {
            JSONObject().put("id", it.id).put("name", it.name?.take(64)).apply { if (it.on) put("on", true) }
        }))
    }

    // --- file transfer, PROTOCOL §5 `file_*` ---

    fun fileOffer(id: String, name: String, size: Long, mime: String?) = JSONObject()
        .put("t", T_FILE_OFFER)
        .put("id", id)
        .put("name", name)
        .put("size", size)
        .apply { if (!mime.isNullOrEmpty()) put("mime", mime) }

    fun fileAccept(id: String) = JSONObject().put("t", T_FILE_ACCEPT).put("id", id)

    fun fileReject(id: String, reason: String) = JSONObject()
        .put("t", T_FILE_REJECT).put("id", id).put("reason", reason)

    /** Standard Base64 needs no JSON escapes. Encode straight into the queued frame before the buffer is reused. */
    fun fileChunk(id: String, seq: Int, buffer: ByteArray, length: Int): ByteArray {
        require(length in 0..minOf(buffer.size, FILE_CHUNK))
        val header = "{\"t\":\"$T_FILE_CHUNK\",\"id\":${JSONObject.quote(id)},\"seq\":$seq,\"data\":\"".toByteArray()
        return withBase64(header, buffer, length)
    }

    private fun withBase64(header: ByteArray, buffer: ByteArray, length: Int): ByteArray {
        val json = header.copyOf(header.size + 4 * ((length + 2) / 3) + 2)
        val end = header.size + Base64.encodeIntoByteArray(buffer, json, destinationOffset = header.size, endIndex = length)
        json[end] = '"'.code.toByte()
        json[end + 1] = '}'.code.toByte()
        return json
    }

    fun fileAck(id: String, seq: Int) = JSONObject().put("t", T_FILE_ACK).put("id", id).put("seq", seq)

    fun fileDone(id: String, sha256Hex: String) = JSONObject()
        .put("t", T_FILE_DONE).put("id", id).put("sha256", sha256Hex)

    fun fileResult(id: String, ok: Boolean, reason: String? = null) = JSONObject()
        .put("t", T_FILE_RESULT).put("id", id).put("ok", ok)
        .apply { if (reason != null) put("reason", reason) }

    fun fileCancel(id: String, reason: String) = JSONObject()
        .put("t", T_FILE_CANCEL).put("id", id).put("reason", reason)
}
