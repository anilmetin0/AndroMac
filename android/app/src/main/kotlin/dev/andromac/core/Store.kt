// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.core

import android.annotation.SuppressLint
import android.app.Activity
import android.app.UiModeManager
import android.companion.CompanionDeviceManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.icu.text.MeasureFormat
import android.icu.util.Measure
import android.icu.util.MeasureUnit
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import dev.andromac.BuildConfig
import dev.andromac.R
import dev.andromac.feature.ClipHistory
import dev.andromac.feature.FindPhone
import dev.andromac.feature.SystemBridge
import dev.andromac.feature.UpdateCheck
import dev.andromac.feature.Updater
import dev.andromac.net.LinkService
import dev.andromac.ui.HomeActivity
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.security.PrivateKey
import java.util.Locale
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Persistent identity, the single paired peer, and the user toggles.
 *
 * The static private key is wrapped before it goes to disk: the PKCS#8 blob is encrypted
 * with an AES-256-GCM key held in the AndroidKeyStore and saved as `iv || ciphertext`. The
 * wrapping key is non-exportable; someone who reads the prefs file on a rooted device or
 * out of an adb backup cannot recover the private key.
 *
 * EXCEPTION: on a device whose Keystore fails to wrap ([wrap] returns null), the key is stored
 * in the clear in the app's private preferences, rather than losing the identity. It is wrapped
 * as soon as the Keystore works again ([identity]).
 *
 * LIMITS: during ECDH the key sits in process memory in the clear (the P-256 key itself is
 * not kept in the Keystore — `PURPOSE_AGREE_KEY` is API 31+, minSdk is 29). User
 * authentication is not required: the link must come up even while the screen is locked.
 */
class Store(context: Context) {

    private val app = context.applicationContext
    private val prefs = app.getSharedPreferences("andromac", Context.MODE_PRIVATE)

    // --- persistent identity ---

    private fun b64(v: ByteArray) = Base64.encodeToString(v, Base64.NO_WRAP)
    private fun unb64(v: String) = Base64.decode(v, Base64.NO_WRAP)

    fun identity(): Pair<PrivateKey, ByteArray> = synchronized(LOCK) {
        val pub = prefs.getString(K_PUB, null)
        val wrapped = prefs.getString(K_PRIV_WRAPPED, null)
        val legacy = prefs.getString(K_PRIV, null)

        if (pub != null && wrapped != null) {
            unwrap(unb64(wrapped))?.let { return Crypto.decodePrivate(it) to unb64(pub) }
            // The wrapping key is gone or invalid (fingerprint reset, device restored):
            // the private key is unrecoverable. Silently switching to a new identity would
            // break the pairing too, so we clear the pairing here — the user re-pairs.
            Log.w(Link.TAG, "static key could not be unwrapped, regenerating identity")
            unpair()
            prefs.edit().remove(K_SAVED_MACS).apply()    // every saved Mac pinned the old identity
        } else if (pub != null && legacy != null) {
            // Migration: the plaintext record is wrapped and then deleted.
            val bytes = unb64(legacy)
            wrap(bytes)?.let {
                prefs.edit().putString(K_PRIV_WRAPPED, b64(it)).remove(K_PRIV).apply()
            }
            return Crypto.decodePrivate(bytes) to unb64(pub)
        }

        val kp = Crypto.generateKeyPair()
        val pubBytes = Crypto.encodePublic(kp.public)
        val privBytes = Crypto.encodePrivate(kp.private)
        val edit = prefs.edit().putString(K_PUB, b64(pubBytes)).remove(K_REMOTE_ID)
        val sealed = wrap(privBytes)
        // Some devices have a broken Keystore; there we fall back to plaintext rather than lose the identity.
        if (sealed != null) edit.putString(K_PRIV_WRAPPED, b64(sealed)).remove(K_PRIV)
        else edit.putString(K_PRIV, b64(privBytes)).remove(K_PRIV_WRAPPED)
        edit.apply()
        kp.private to pubBytes
    }

    /** The wrapping key in the AndroidKeyStore; generated if absent. Non-exportable. */
    private fun wrapKey(): SecretKey {
        val ks = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        (ks.getEntry(WRAP_ALIAS, null) as? KeyStore.SecretKeyEntry)?.secretKey?.let { return it }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        gen.init(
            KeyGenParameterSpec.Builder(
                WRAP_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return gen.generateKey()
    }

    private fun wrap(plain: ByteArray): ByteArray? = try {
        val c = Cipher.getInstance(WRAP_TRANSFORM)
        c.init(Cipher.ENCRYPT_MODE, wrapKey())
        c.iv + c.doFinal(plain)
    } catch (e: Exception) {
        if (!warnedWrap) {
            warnedWrap = true
            Log.w(Link.TAG, "no Keystore wrapping available, storing the key in the clear", e)
        }
        null
    }

    private fun unwrap(blob: ByteArray): ByteArray? = try {
        require(blob.size > IV_LEN)
        val c = Cipher.getInstance(WRAP_TRANSFORM)
        c.init(Cipher.DECRYPT_MODE, wrapKey(), GCMParameterSpec(128, blob, 0, IV_LEN))
        c.doFinal(blob, IV_LEN, blob.size - IV_LEN)
    } catch (e: Exception) {
        Log.w(Link.TAG, "could not unwrap the stored key: ${e.message}")
        null
    }

    // --- paired Mac ---

    var pairedKey: ByteArray?
        get() = prefs.getString(K_PEER_KEY, null)?.let(::unb64)
        set(v) = prefs.edit().apply {
            if (v == null) remove(K_PEER_KEY) else putString(K_PEER_KEY, b64(v))
            remove(K_PREVIOUS_MAC)
            remove(K_FORGOTTEN_BY)
        }.apply()

    var pairedName: String
        get() = prefs.getString(K_PEER_NAME, "") ?: ""
        set(v) = prefs.edit().putString(K_PEER_NAME, v).apply()

    var macShape: Protocol.MacShape
        get() = Protocol.MacShape.of(prefs.getString(K_MAC_SHAPE, null))
        set(v) = prefs.edit().putString(K_MAC_SHAPE, v.name.lowercase(Locale.ROOT)).apply()

    /** The LAN the Mac was last reached on (`LinkService.networkKey`). */
    var macNetwork: String?
        get() = prefs.getString(K_MAC_NETWORK, null)
        set(v) = prefs.edit().apply {
            if (v == null) remove(K_MAC_NETWORK) else putString(K_MAC_NETWORK, v)
        }.apply()

    /** Last address that worked — tried before the mDNS scan (PROTOCOL §1). */
    var lastEndpoint: String?
        get() = prefs.getString(K_ENDPOINT, null)
        set(v) = prefs.edit().apply {
            if (v == null) remove(K_ENDPOINT) else putString(K_ENDPOINT, v)
        }.apply()

    fun unpair() {
        prefs.edit().remove(K_PEER_KEY).remove(K_PEER_NAME).remove(K_MAC_SHAPE).remove(K_ENDPOINT).remove(K_MAC_NETWORK).apply()
    }

    val isPaired: Boolean get() = pairedKey != null

    // --- saved Macs ---
    //
    // The active slot above is what the link dials; this list is the Macs the user can switch
    // back to without pairing again. Local only: the Mac never hears about it.

    /** [key] is the Mac's static key in Base64, [lastSeen] epoch millis (0 = never). */
    data class SavedMac(
        val key: String, val name: String, val host: String, val lastSeen: Long,
        val endpoint: String? = null,
        val addresses: Protocol.MacAddresses? = null,
        val manualAddress: String? = null,
        /** The LAN it was last reached on, as [macNetwork]. */
        val network: String? = null,
        /** Its way in from another network, null while the Mac has that off. */
        val remote: Protocol.Remote? = null,
        /** It has done the handshake with ML-KEM, so one without it is no longer good enough. */
        val hybrid: Boolean = false,
        /** What it shares with this phone alone (PROTOCOL §2), wrapped like the static key. */
        val secret: String? = null,
        val shape: Protocol.MacShape = Protocol.MacShape.NOTCH,
    )

    /**
     * Every saved Mac. The active one is always among them: a pairing made before this list
     * existed, or confirmed and not connected yet, shows up with what the active slot knows.
     */
    val savedMacs: List<SavedMac>
        get() {
            val stored = runCatching {
                val a = JSONArray(prefs.getString(K_SAVED_MACS, null) ?: "[]")
                List(a.length()) { i ->
                    a.getJSONObject(i).run {
                        SavedMac(
                            getString("k"), optString("n"), optString("h"), optLong("s"),
                            optString("endpoint").ifEmpty { null },
                            optJSONObject("mac_addresses")?.let(Protocol::readMacAddresses),
                            optString("manual_address").ifEmpty { null },
                            optString("network").ifEmpty { null },
                            optJSONObject("remote")?.let(Protocol::readRemote),
                            optBoolean("hybrid"),
                            optString("secret").ifEmpty { null },
                            Protocol.MacShape.of(optString("shape")),
                        )
                    }
                }
            }.getOrDefault(emptyList())
            val key = prefs.getString(K_PEER_KEY, null) ?: return stored
            val endpoint = lastEndpoint
            // The Mac may have been renamed: its hello changes the active name only.
            return if (stored.any { it.key == key }) stored.map {
                if (it.key == key) it.copy(name = pairedName.ifEmpty { it.name }, endpoint = it.endpoint ?: endpoint, shape = macShape) else it
            } else stored + SavedMac(
                key, pairedName, endpoint?.let(NetworkInfo::parseLastEndpoint)?.host.orEmpty(), 0, endpoint, shape = macShape,
            )
        }

    /** Same Base64 representation as SavedMac.key, for matching a list already read. */
    val activeMacKey: String? get() = prefs.getString(K_PEER_KEY, null)

    /** The saved entry of the Mac the link dials, null while unpaired. */
    val activeMac: SavedMac?
        get() = activeMacKey?.let { k -> savedMacs.firstOrNull { it.key == k } }

    private fun writeMacs(list: List<SavedMac>) {
        val a = JSONArray()
        list.forEach {
            a.put(JSONObject().put("k", it.key).put("n", it.name).put("h", it.host).put("s", it.lastSeen)
                .put("endpoint", it.endpoint).put("mac_addresses", it.addresses?.json())
                .put("manual_address", it.manualAddress).put("network", it.network)
                .put("remote", it.remote?.json()).put("hybrid", it.hybrid).put("secret", it.secret)
                .put("shape", it.shape.name.lowercase(Locale.ROOT)))
        }
        prefs.edit().putString(K_SAVED_MACS, a.toString()).apply()
    }

    fun setManualMacAddress(value: String?) = synchronized(LOCK) {
        val key = prefs.getString(K_PEER_KEY, null) ?: return@synchronized
        writeMacs(savedMacs.map { if (it.key == key) it.copy(manualAddress = value) else it })
    }

    fun rememberMacAddresses(key: ByteArray, addresses: Protocol.MacAddresses) = synchronized(LOCK) {
        val id = b64(key)
        val list = savedMacs
        if (list.any { it.key == id && it.addresses != addresses }) {
            writeMacs(list.map { if (it.key == id) it.copy(addresses = addresses) else it })
        }
    }

    fun rememberRemote(key: ByteArray, remote: Protocol.Remote) = synchronized(LOCK) {
        val id = b64(key)
        val list = savedMacs
        val value = remote.takeIf { it.id != null }
        if (list.any { it.key == id && it.remote != value }) {
            writeMacs(list.map { if (it.key == id) it.copy(remote = value) else it })
        }
    }

    fun rememberHybrid(key: ByteArray) = synchronized(LOCK) {
        val id = b64(key)
        val list = savedMacs
        if (list.any { it.key == id && !it.hybrid }) writeMacs(list.map { if (it.key == id) it.copy(hybrid = true) else it })
    }

    /** Not kept where the Keystore cannot wrap it; the Mac then goes on without. */
    fun rememberSecret(key: ByteArray, secret: ByteArray) = synchronized(LOCK) {
        val id = b64(key)
        val wrapped = wrap(secret)?.let(::b64) ?: return@synchronized
        writeMacs(savedMacs.map { if (it.key == id) it.copy(secret = wrapped) else it })
    }

    fun secretOf(key: ByteArray): ByteArray? =
        b64(key).let { id -> savedMacs.firstOrNull { it.key == id }?.secret }?.let { unwrap(unb64(it)) }

    fun isHybrid(key: ByteArray): Boolean = b64(key).let { id -> savedMacs.any { it.key == id && it.hybrid } }

    /**
     * The Mac with [key] answered from [host], or its session just ended: remember both, and when.
     * [network] null (reached over a VPN) keeps the LAN it was last reached on, [host] null (over
     * [dev.andromac.net.Remote]) its last address.
     */
    fun seenMac(
        key: ByteArray, host: String?, endpoint: String? = null, network: String? = null,
    ): Unit = synchronized(LOCK) {
        val k = b64(key)
        val list = savedMacs.toMutableList()
        val i = list.indexOfFirst { it.key == k }
        val active = k == prefs.getString(K_PEER_KEY, null)
        if (i < 0 && !active) return    // forgotten while its session was still up
        val name = if (active) pairedName else list[i].name
        val mac = (list.getOrNull(i) ?: SavedMac(k, name, host.orEmpty(), 0)).let {
            it.copy(
                name = name, host = host ?: it.host, lastSeen = System.currentTimeMillis(),
                endpoint = endpoint ?: it.endpoint, network = network ?: it.network,
            )
        }
        if (active && endpoint != null) {
            prefs.edit().putString(K_ENDPOINT, endpoint).apply()
            if (network != null) macNetwork = network
        }
        if (i < 0) list += mac else list[i] = mac
        writeMacs(list)
    }

    /** Makes [mac] the one the link dials; the old active Mac stays saved. */
    fun activate(mac: SavedMac) = synchronized(LOCK) {
        writeMacs(savedMacs)
        unpair()
        pairedKey = unb64(mac.key)
        pairedName = mac.name
        macShape = mac.shape
        lastEndpoint = mac.endpoint
        macNetwork = mac.network
    }

    /** [SavedMac.key] for a raw public key. */
    fun keyOf(pub: ByteArray): String = b64(pub)

    /** The saved Mac with this key, other than the active one. */
    fun otherMac(key: ByteArray): SavedMac? {
        val id = b64(key)
        return if (id == activeMacKey) null else savedMacs.firstOrNull { it.key == id }
    }

    /** Drops [mac] from this phone; the active one is unpaired, as before this list existed. */
    fun forget(mac: SavedMac) = synchronized(LOCK) {
        writeMacs(savedMacs.filter { it.key != mac.key })
        if (mac.key == prefs.getString(K_PEER_KEY, null)) unpair()
        // Without a Mac there is nobody to read sign-in codes for (`Permission.CODES`); the next one is asked about again.
        if (savedMacs.isEmpty()) unlinkMacs(app)
    }

    /** The Mac that said it no longer knows this phone, until another one is in use. */
    val forgottenBy: String? get() = prefs.getString(K_FORGOTTEN_BY, null)

    /** The Mac with [key] no longer knows this phone: as if it was removed here. On to the one seen last, if there is another. */
    fun forgottenBy(key: ByteArray) = synchronized(LOCK) {
        val id = b64(key)
        val mac = savedMacs.firstOrNull { it.key == id } ?: return@synchronized
        forget(mac)
        if (isPaired) return@synchronized
        val next = savedMacs.maxByOrNull { it.lastSeen }
        if (next != null) activate(next) else prefs.edit().putString(K_FORGOTTEN_BY, mac.name).apply()
    }

    /** Clears the active slot for a new pairing, keeping the current Mac saved and in mind. */
    fun unpairKeepingSaved() = synchronized(LOCK) {
        writeMacs(savedMacs)
        activeMacKey?.let { prefs.edit().putString(K_PREVIOUS_MAC, it).apply() }
        unpair()
    }

    /** The user confirmed the code: this Mac is the active one from here on. [hybrid]: it was shown with ML-KEM. */
    fun pair(key: ByteArray, name: String, hybrid: Boolean, shape: Protocol.MacShape) = synchronized(LOCK) {
        unpairKeepingSaved()     // the link may be back on the Mac in use before while the code was compared
        pairedKey = key
        pairedName = name
        macShape = shape
        // Both sides start over: the Mac sends its secret again.
        writeMacs(savedMacs.map { if (it.key == b64(key)) it.copy(secret = null) else it })
        if (hybrid) rememberHybrid(key)
    }

    /** The new pairing came to nothing: back to the Mac it was to replace. False when there is none. */
    fun restorePreviousMac(): Boolean = synchronized(LOCK) {
        val key = prefs.getString(K_PREVIOUS_MAC, null)
        val mac = savedMacs.firstOrNull { it.key == key }
        if (isPaired || mac == null) return false
        activate(mac)
        true
    }

    // --- user toggles ---

    /** With a second Mac paired each keeps its own switches: one must not silence the phone for the other. */
    val sharesSettings: Boolean get() = savedMacs.size == 1

    fun shared(setting: SharedSetting) =
        SettingState(prefs.getBoolean(setting.pref, setting.byDefault), prefs.getLong(setting.pref + CHANGED, 0))

    /** Through `SettingsSync`, which also applies the change and tells the Mac. */
    fun setShared(setting: SharedSetting, state: SettingState) =
        prefs.edit().putBoolean(setting.pref, state.on).putLong(setting.pref + CHANGED, state.changed).apply()

    val syncBattery: Boolean get() = shared(SharedSetting.BATTERY).on

    var showMacBattery: Boolean
        get() = prefs.getBoolean(K_SHOW_MAC_BATTERY, true)
        set(v) = prefs.edit().putBoolean(K_SHOW_MAC_BATTERY, v).apply()

    /** The Mac's song in Android's media controls ([dev.andromac.feature.MacPlayerCard]). */
    var showMacSong: Boolean
        get() = prefs.getBoolean(K_MAC_SONG, true)
        set(v) = prefs.edit().putBoolean(K_MAC_SONG, v).apply()

    /** While that song plays, the volume buttons set the Mac's volume. */
    var macVolumeKeys: Boolean
        get() = prefs.getBoolean(K_MAC_VOLUME_KEYS, true)
        set(v) = prefs.edit().putBoolean(K_MAC_VOLUME_KEYS, v).apply()

    /** Settings › Theme, by name; unset follows the system. */
    var theme: String?
        get() = prefs.getString(K_THEME, null)
        set(v) = prefs.edit().putString(K_THEME, v).apply()

    /** Which version and language the launcher's list of widgets has its pictures from. */
    var widgetPreviews: String?
        get() = prefs.getString(K_WIDGET_PREVIEWS, null)
        set(v) = prefs.edit().putString(K_WIDGET_PREVIEWS, v).apply()

    /** The active Mac's battery when it was last here, for while it is away. */
    fun keepMacBattery(battery: Protocol.MacBattery) {
        val key = activeMacKey ?: return
        prefs.edit().putString(K_MAC_BATTERY, battery.json().put("mac", key).put("at", System.currentTimeMillis()).toString()).apply()
    }

    /** The Mac's battery now, or what it had last. Null with it switched off. */
    fun macBattery(state: Link.State): Protocol.MacBattery? {
        if (!showMacBattery) return null
        if (state is Link.State.Connected) return state.macBattery
        val kept = prefs.getString(K_MAC_BATTERY, null)?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return null
        if (kept.optString("mac") != activeMacKey) return null
        return Protocol.readMacBattery(kept)?.aged(System.currentTimeMillis() - kept.optLong("at"))
    }

    fun macBatteryLabel(state: Link.State, includeName: Boolean = true): String? {
        val battery = macBattery(state) ?: return null
        val name = (state as? Link.State.Connected)?.peerName
        val locale = app.resources.configuration.locales[0]
        val time = battery.minutesLeft?.let { minutes ->
            val parts = listOf(Measure(minutes / 60, MeasureUnit.HOUR), Measure(minutes % 60, MeasureUnit.MINUTE)).filter { it.number != 0 }
            MeasureFormat.getInstance(locale, MeasureFormat.FormatWidth.SHORT).formatMeasures(*parts.toTypedArray())
        }
        val charging = time?.let { app.getString(R.string.mac_battery_full_in, it) } ?: app.getString(R.string.mac_battery_charging)
        val label = battery.label(name.takeIf { includeName }, locale, charging, app.getString(R.string.mac_battery_plugged_in))
        return if (time != null && !battery.onAC) "$label · ${app.getString(R.string.mac_battery_left, time)}" else label
    }

    fun observeShowMacBattery(onChange: () -> Unit) = observe(setOf(K_SHOW_MAC_BATTERY), onChange)

    /** What the Mac can change too: the shared switches and each app's tier. */
    fun observeShared(onChange: () -> Unit) = observe(SharedSetting.entries.map { it.pref }.toSet() + K_MODES, onChange)

    private fun observe(keys: Set<String>, onChange: () -> Unit): () -> Unit {
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key -> if (key in keys) onChange() }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        return { prefs.unregisterOnSharedPreferenceChangeListener(listener) }
    }

    val syncClipboard: Boolean get() = shared(SharedSetting.CLIPBOARD).on

    /** Report the playing track to the Mac and accept transport commands from it. Requires notification access. */
    val syncMedia: Boolean get() = shared(SharedSetting.MEDIA).on

    /** Show timers, routes, deliveries and downloads under way on the Mac. Requires notification access. */
    val syncLive: Boolean get() = shared(SharedSetting.LIVE).on

    // --- clipboard details ---

    /** Write text arriving from the Mac into the clipboard automatically. When off, only a notification is posted. */
    var clipboardAutoPaste: Boolean
        get() = prefs.getBoolean(K_CLIP_AUTO, true)
        set(v) = prefs.edit().putBoolean(K_CLIP_AUTO, v).apply()

    /**
     * Show a notification when the Mac's clipboard arrives. Off by default: the text is already on
     * the clipboard, and a notification for every copy is noise. If auto-paste is off, the
     * notification is the only route left, so it is shown then whatever this says.
     */
    var clipboardNotify: Boolean
        get() = prefs.getBoolean(K_CLIP_NOTIFY, false)
        set(v) = prefs.edit().putBoolean(K_CLIP_NOTIFY, v).apply()

    /**
     * Never send clipboard content flagged as sensitive. Password managers and OTP fields
     * set `android.content.extra.IS_SENSITIVE` when copying, on every version. Default OFF since 1.10:
     * an authenticator code copied on the phone is exactly what people want on the Mac. Sensitive
     * clips go out flagged, and neither side keeps them in its history.
     */
    var clipboardSkipSensitive: Boolean
        get() = prefs.getBoolean(K_CLIP_SENSITIVE, false)
        set(v) = prefs.edit().putBoolean(K_CLIP_SENSITIVE, v).apply()

    val syncNotifications: Boolean get() = shared(SharedSetting.NOTIFICATIONS).on

    // --- notification app filter ---
    //
    // THREE tiers per app. The default is FULL (block-list model): the user must not
    // silently lose notifications from an app they just installed.
    //   OFF        : send nothing. The filter runs at the source, so the radio never wakes.
    //   TITLE_ONLY : "New notification from X" is sent; title/text/actions are NOT.
    //                For apps whose content is sensitive: banking, health, messaging.
    //   FULL       : everything is sent.

    fun modeFor(pkg: String): Int = appModes[pkg] ?: MODE_FULL

    val appModes: Map<String, Int>
        get() = modeCache ?: synchronized(LOCK) {
            modeCache ?: decode(prefs.getStringSet(K_MODES, null) ?: migrateFromBlockList())
                .also { modeCache = it }
        }

    fun setMode(pkg: String, mode: Int) = synchronized(LOCK) {
        val updated = appModes.toMutableMap().apply {
            if (mode == MODE_FULL) remove(pkg) else put(pkg, mode)   // do not store the default
        }
        prefs.edit().putStringSet(K_MODES, updated.map { "${it.key}$SEP${it.value}" }.toSet()).apply()
        modeCache = updated.toMap()
    }

    private fun decode(raw: Set<String>): Map<String, Int> = raw.mapNotNull { entry ->
        val (pkg, value) = splitEntry(entry) ?: return@mapNotNull null
        val mode = value.toIntOrNull() ?: return@mapNotNull null
        if (mode in MODE_OFF..MODE_FULL) pkg to mode else null
    }.toMap()

    /** Migrates the binary block list from older versions to the three-tier model. */
    private fun migrateFromBlockList(): Set<String> {
        val legacy = prefs.getStringSet(K_BLOCKED, emptySet()).orEmpty()
        val migrated = legacy.map { "$it$SEP$MODE_OFF" }.toSet()
        prefs.edit().putStringSet(K_MODES, migrated).remove(K_BLOCKED).apply()
        return migrated
    }

    // Capture the preference set under LOCK, then decode and sort outside the relay's lock.
    private val appList: AppList
        get() = synchronized(LOCK) {
            listCache ?: AppList(prefs.getStringSet(K_SEEN, null).orEmpty()).also { listCache = it }
        }

    private class AppList(raw: Set<String>) {
        val labels by lazy { raw.mapNotNull(::splitEntry).toMap() }
        val sorted by lazy { labels.map { (pkg, label) -> Protocol.AppLabel(pkg, label) }.sortedBy { it.sortKey } }
    }

    val seenAppCount: Int get() = appList.labels.size

    val appsByLabel: List<Protocol.AppLabel>
        get() = appList.sorted

    fun recordApp(pkg: String, label: String): Unit = synchronized(LOCK) {
        val current = prefs.getStringSet(K_SEEN, emptySet()) ?: emptySet()
        val entry = "$pkg$SEP$label"
        if (current.contains(entry)) return
        // A rename needs only the key boundary, not a decoded label for every saved app.
        val updated = current.filterNotTo(LinkedHashSet(current.size + 1)) {
            pkg.isNotEmpty() && it.startsWith(pkg) && separatorIndex(it) == pkg.length
        }
        updated += entry
        listCache = null
        prefs.edit().putStringSet(K_SEEN, updated).apply()
    }

    fun forgetApps() = synchronized(LOCK) {
        listCache = null
        prefs.edit().remove(K_SEEN).remove(K_MODES).apply()
        modeCache = null
    }

    /**
     * Send only while the phone is locked. Seeing the same notification again on the Mac
     * while looking at the phone is pointless; when off, everything is always sent.
     * Default OFF.
     */
    var onlyWhenLocked: Boolean
        get() = prefs.getBoolean(K_ONLY_LOCKED, false)
        set(v) = prefs.edit().putBoolean(K_ONLY_LOCKED, v).apply()

    /**
     * Also send silent notifications (IMPORTANCE_LOW and below). Default OFF: they raise
     * no sound or banner on the phone either, so surfacing them on the Mac is mostly noise.
     */
    var syncSilentNotifications: Boolean
        get() = prefs.getBoolean(K_SYNC_SILENT, false)
        set(v) = prefs.edit().putBoolean(K_SYNC_SILENT, v).apply()

    /**
     * The alarm-stream level "find my phone" saved before raising it, or -1 when nothing is
     * outstanding. Persisted rather than kept in memory: a process death during the 30 s alarm
     * would otherwise leave the user's alarm stream pinned at maximum with no way back.
     */
    var savedAlarmVolume: Int
        get() = prefs.getInt(K_ALARM_VOLUME, -1)
        set(v) = prefs.edit().apply {
            if (v < 0) remove(K_ALARM_VOLUME) else putInt(K_ALARM_VOLUME, v)
        }.apply()

    /** The Mac turned Do Not Disturb on here and has not turned it off. Kept, for the same reason. */
    var dndFromMac: Boolean
        get() = prefs.getBoolean(K_DND_FROM_MAC, false)
        set(v) = prefs.edit().putBoolean(K_DND_FROM_MAC, v).apply()

    /** The ringer to put back after a call on the Mac, null when nothing is owed. Kept, for the same reason. */
    var ringerLoan: RingerLoan?
        get() = prefs.getString(K_RINGER_LOAN, null)?.split(SEP)?.map(String::toInt)?.let { (before, set) -> RingerLoan(before, set) }
        set(v) = prefs.edit().putString(K_RINGER_LOAN, v?.run { "$before$SEP$set" }).apply()

    /** The Mac set the ringer to silent, with which Android turns Do Not Disturb on by itself. */
    var silentFromMac: Boolean
        get() = prefs.getBoolean(K_SILENT_FROM_MAC, false)
        set(v) = prefs.edit().putBoolean(K_SILENT_FROM_MAC, v).apply()

    // --- connection ---

    /**
     * When Connect was last tapped here; 0 if never. A Mac from before 1.13 still has an auto-connect
     * switch and lets the newer side win (PROTOCOL §3); on this side it is always on.
     */
    var autoConnectChanged: Long
        get() = prefs.getLong(K_AUTO_CONNECT_CHANGED, 0)
        set(v) = prefs.edit().putLong(K_AUTO_CONNECT_CHANGED, v).apply()

    /** Where the Mac is found from another network, while that is on. With several Macs the switch is only theirs. */
    val remoteMac: Protocol.Remote? get() = activeMac?.remote?.takeIf { !sharesSettings || shared(SharedSetting.REMOTE).on }

    /** This phone's iroh key as hex, kept so that a link at home does not load iroh to say it. */
    var remoteId: String?
        get() = prefs.getString(K_REMOTE_ID, null)
        set(v) = prefs.edit().putString(K_REMOTE_ID, v).apply()

    // --- file transfer ---

    /** Accept `file_offer` from the Mac and show the share-sheet target. Default ON. */
    val autoConnect: Boolean get() = shared(SharedSetting.AUTO_CONNECT).on
    val fileTransfer: Boolean get() = shared(SharedSetting.FILES).on

    /**
     * Skip the Accept/Decline notification. Default ON. Only the pinned Mac can reach the
     * session at all (PROTOCOL §3), so this is a convenience toggle, not a security boundary.
     */
    var fileAutoAccept: Boolean
        get() = prefs.getBoolean(K_FILE_AUTO_ACCEPT, true)
        set(v) = prefs.edit().putBoolean(K_FILE_AUTO_ACCEPT, v).apply()

    // --- messages ---

    /**
     * Messages on the Mac (feature/SmsBridge.kt). Default OFF: texts carry one-time codes and
     * private conversations, so nothing is read until the user turns it on or grants SMS access.
     */
    var sms: Boolean
        get() = prefs.getBoolean(K_SMS, false)
        set(v) = prefs.edit().putBoolean(K_SMS, v).apply()

    /** Recent calls and contacts on the Mac (feature/CallBridge.kt). Default OFF, as [sms] and for the same reason. */
    var calls: Boolean
        get() = prefs.getBoolean(K_CALLS, false)
        set(v) = prefs.edit().putBoolean(K_CALLS, v).apply()

    /**
     * The next PendingIntent request code for a sent-text result. Kept across restarts: a part
     * still with the radio from before must never share a code, and so the result, with a new one.
     */
    var smsRequestCode: Int
        get() = prefs.getInt(K_SMS_REQUEST, 0)
        set(v) = prefs.edit().putInt(K_SMS_REQUEST, v).apply()

    // --- updates ---

    /**
     * Default ON. This is the single thing that ever leaves the local network: one request to
     * api.github.com when the app is opened or the link to the Mac comes up, once a day
     * unless set to less
     * (feature/UpdateCheck.kt, ui/UpdateSettingsActivity.kt `updateInBackgroundIfDue`).
     *
     * It was opt-in until 1.0. An app distributed as an APK outside any store has no other way to
     * tell its user that a fix exists, and a stale build of something holding a long-lived key on
     * the local network is the worse trade. It is one switch away, in Updates. Google Play's build
     * never asks: Play updates it.
     */
    var updateCheck: Boolean
        get() = !BuildConfig.FROM_PLAY && prefs.getBoolean(K_UPDATE_CHECK, true)
        set(v) = prefs.edit().putBoolean(K_UPDATE_CHECK, v).apply()

    /** Days between two checks, one of [UpdateCheck.EVERY]. */
    var updateDays: Int
        get() = prefs.getInt(K_UPDATE_DAYS, 1)
        set(v) = prefs.edit().putInt(K_UPDATE_DAYS, v).apply()

    /** The Mac has shown this phone's screen or an app of it: what Android wants for that was set up once. */
    var shownOnMac: Boolean
        get() = prefs.getBoolean(K_SHOWN_ON_MAC, false)
        set(v) = prefs.edit().putBoolean(K_SHOWN_ON_MAC, v).apply()

    /** The copy watcher was running and the user has not turned it off since; see CopyWatcher.warnIfStuck. */
    var copyWatcherOn: Boolean
        get() = prefs.getBoolean(K_COPY_WATCHER_ON, false)
        set(v) = prefs.edit().putBoolean(K_COPY_WATCHER_ON, v).apply()

    /** How often the Mac's question for the clipboard was put to the user since they last sent it. */
    var clipAsks: Int
        get() = prefs.getInt(K_CLIP_ASKS, 0)
        set(v) = prefs.edit().putInt(K_CLIP_ASKS, v).apply()

    /** The release the user chose to skip, so the launch prompt asks once per release, not daily. */
    var updateSkipped: String
        get() = prefs.getString(K_UPDATE_SKIPPED, "") ?: ""
        set(v) = prefs.edit().putString(K_UPDATE_SKIPPED, v).apply()

    /** Epoch millis of the last completed check, 0 = never. */
    var updateLastCheck: Long
        get() = prefs.getLong(K_UPDATE_LAST, 0L)
        set(v) = prefs.edit().putLong(K_UPDATE_LAST, v).apply()

    /**
     * The release the last check found, or null when up to date. Persisted with its commit, build
     * and beta flag so the main screen can re-apply [UpdateCheck.isNewer] after a restart without
     * another request, and its label matches [updateSkipped].
     */
    var updateFound: UpdateCheck.Release?
        get() {
            val v = prefs.getString(K_UPDATE_FOUND_VERSION, null)?.let(Version::find) ?: return null
            val u = prefs.getString(K_UPDATE_FOUND_URL, null) ?: return null
            val build = prefs.getInt(K_UPDATE_FOUND_BUILD, -1).takeIf { it >= 0 }
            return UpdateCheck.Release(
                v, prefs.getString(K_UPDATE_FOUND_COMMIT, null), u,
                build = build, prerelease = prefs.getBoolean(K_UPDATE_FOUND_PRERELEASE, false),
            )
        }
        set(r) = prefs.edit().apply {
            if (r == null) remove(K_UPDATE_FOUND_VERSION).remove(K_UPDATE_FOUND_COMMIT).remove(K_UPDATE_FOUND_URL)
                .remove(K_UPDATE_FOUND_BUILD).remove(K_UPDATE_FOUND_PRERELEASE)
            else putString(K_UPDATE_FOUND_VERSION, r.version.toString())
                .putString(K_UPDATE_FOUND_COMMIT, r.commit)
                .putString(K_UPDATE_FOUND_URL, r.url)
                .putInt(K_UPDATE_FOUND_BUILD, r.build ?: -1)
                .putBoolean(K_UPDATE_FOUND_PRERELEASE, r.prerelease)
        }.apply()

    /** The channel [updateFound] was found on: true for beta. A release of the other channel is not offered. */
    var updateFoundBeta: Boolean
        get() = prefs.getBoolean(K_UPDATE_FOUND_BETA, false)
        set(v) = prefs.edit().putBoolean(K_UPDATE_FOUND_BETA, v).apply()

    // --- permissions ---

    /** Which missing permissions the user dismissed the banner for, so it stays gone for those. */
    var permissionsDismissed: String
        get() = prefs.getString(K_PERM_DISMISSED, "") ?: ""
        set(v) = prefs.edit().putString(K_PERM_DISMISSED, v).apply()

    /**
     * The runtime permissions the app has asked for. Android shows the dialog only until the user
     * denies it for good, and does not say when that happened; asked before plus no rationale
     * means it did (ui/Permissions.kt, grant).
     */
    var permissionsAsked: Set<String>
        get() = prefs.getStringSet(K_PERM_ASKED, emptySet()).orEmpty()
        set(v) = prefs.edit().putStringSet(K_PERM_ASKED, v).apply()

    /** The setup flow was shown once. It never opens on its own again; Settings has it. */
    var onboardingDone: Boolean
        get() = prefs.getBoolean(K_ONBOARDING_DONE, false)
        set(v) = prefs.edit().putBoolean(K_ONBOARDING_DONE, v).apply()

    /** The release whose highlights were shown (ui/WhatsNewActivity.kt). */
    var whatsNewSeen: String
        get() = prefs.getString(K_WHATS_NEW_SEEN, null).orEmpty()
        set(v) = prefs.edit().putString(K_WHATS_NEW_SEEN, v).apply()

    /**
     * What the Mac calls this phone: the name the user gave it in Settings (About phone), then
     * the Bluetooth name, then the model ("SM-S926B") as the last resort. 64 chars, as the Mac clips.
     */
    val deviceName: String
        get() = clip(systemName() ?: android.os.Build.MODEL, 64)

    private fun systemName(): String? {
        val cr = app.contentResolver
        // bluetooth_name is not a public key: newer releases may refuse to read it.
        return sequenceOf(
            { android.provider.Settings.Global.getString(cr, android.provider.Settings.Global.DEVICE_NAME) },
            { android.provider.Settings.Secure.getString(cr, "bluetooth_name") },
        ).firstNotNullOfOrNull { read -> runCatching(read).getOrNull()?.trim()?.takeIf { it.isNotEmpty() } }
    }

    companion object {
        /**
         * Read-modify-write sections serialize on this. A per-instance lock is NOT enough:
         * LinkService, NotificationRelay, AppsActivity and ShareActivity each construct their
         * own [Store] object, yet all of them write the same prefs file; separate locks were
         * losing records on concurrent setMode/recordApp calls.
         *
         * Deliberate simplification: a single global lock. Writes are rare and take
         * microseconds; if it ever becomes a bottleneck it can be split into per-key locks.
         */
        private val LOCK = Any()

        /**
         * The decoded [K_MODES] map, shared by every [Store] in the process — the components
         * all live in one process and write the same file, so a per-instance cache would go
         * stale the moment another screen changed a mode. The relay asks for it on every
         * notification and used to pay a full string-set decode each time. Written under
         * [LOCK]; [setMode] and [forgetApps] replace or drop it.
         */
        @Volatile
        private var modeCache: Map<String, Int>? = null

        // Shared across Store instances. Mode-only changes keep the same labels and order.
        private var listCache: AppList? = null

        const val MODE_OFF = 0
        const val MODE_TITLE_ONLY = 1
        const val MODE_FULL = 2

        /** Plaintext record: migrated to the wrapped one on read, written only when the Keystore cannot wrap. */
        const val K_PRIV = "static_priv"
        const val K_PRIV_WRAPPED = "static_priv_wrapped"
        const val K_PUB = "static_pub"
        const val K_PEER_KEY = "peer_key"
        const val K_PEER_NAME = "peer_name"
        const val K_MAC_SHAPE = "mac_shape"
        const val K_ENDPOINT = "last_endpoint"
        const val K_MAC_NETWORK = "mac_network"
        const val K_SAVED_MACS = "saved_macs"
        const val K_PREVIOUS_MAC = "previous_mac"
        const val K_SHOW_MAC_BATTERY = "show_mac_battery"
        private const val K_MAC_BATTERY = "mac_battery"
        private const val K_MAC_SONG = "mac_song"
        private const val K_MAC_VOLUME_KEYS = "mac_volume_keys"
        private const val K_WIDGET_PREVIEWS = "widget_previews"
        const val K_THEME = "theme"
        const val K_BLOCKED = "blocked_apps"
        const val K_SEEN = "seen_apps"
        const val K_SYNC_SILENT = "sync_silent"
        const val CHANGED = "_changed"
        const val K_MODES = "app_modes"
        const val K_ONLY_LOCKED = "only_when_locked"
        const val K_CLIP_AUTO = "clip_auto_paste"
        const val K_CLIP_NOTIFY = "clip_notify"
        const val K_CLIP_SENSITIVE = "clip_skip_sensitive"
        const val K_ALARM_VOLUME = "find_alarm_volume"
        const val K_DND_FROM_MAC = "dnd_from_mac"
        const val K_SILENT_FROM_MAC = "silent_from_mac"
        const val K_RINGER_LOAN = "ringer_loan"
        const val K_FORGOTTEN_BY = "forgotten_by"
        const val K_UPDATE_CHECK = "update_check"
        private const val K_SHOWN_ON_MAC = "shown_on_mac"
        private const val K_CLIP_ASKS = "clip_asks"
        private const val K_COPY_WATCHER_ON = "copy_watcher_on"
        const val K_UPDATE_DAYS = "update_days"
        const val K_UPDATE_LAST = "update_last_check"
        const val K_UPDATE_FOUND_VERSION = "update_found_version"
        const val K_UPDATE_FOUND_COMMIT = "update_found_commit"
        const val K_UPDATE_FOUND_URL = "update_found_url"
        const val K_UPDATE_FOUND_BUILD = "update_found_build"
        const val K_UPDATE_FOUND_PRERELEASE = "update_found_prerelease"
        const val K_UPDATE_FOUND_BETA = "update_found_beta"
        const val K_UPDATE_SKIPPED = "update_skipped"
        const val K_PERM_DISMISSED = "permissions_dismissed"
        const val K_PERM_ASKED = "permissions_asked"
        const val K_ONBOARDING_DONE = "onboarding_done"
        const val K_WHATS_NEW_SEEN = "whats_new_seen"
        const val K_REMOTE_ID = "remote_id"
        const val K_AUTO_CONNECT_CHANGED = "auto_connect_changed"
        const val K_FILE_AUTO_ACCEPT = "file_auto_accept"
        const val K_SMS = "sms"
        const val K_CALLS = "calls"
        const val K_SMS_REQUEST = "sms_request_code"

        // --- static key wrapping ---
        private const val KEYSTORE = "AndroidKeyStore"
        private const val WRAP_ALIAS = "andromac-wrap"
        private const val WRAP_TRANSFORM = "AES/GCM/NoPadding"
        private const val IV_LEN = 12

        /** Avoid logging on every single call when the Keystore is broken. */
        @Volatile
        private var warnedWrap = false
        /**
         * Record separator. `\u0001` is NOT used: SharedPreferences is serialized to XML and
         * XML 1.0 does not permit control characters (Android writes `&#1;` and can read it
         * back itself, but that is invalid XML — backups and external tools break on it).
         * '|' is safe because a package name may only contain [a-zA-Z0-9_.] and we split on
         * the first occurrence.
         */
        const val SEP = '|'

        /** Keeps records written with the legacy `\u0001` separator readable. */
        private const val LEGACY_SEP = '\u0001'

        private fun separatorIndex(entry: String): Int {
            val index = entry.indexOf(SEP)
            return if (index < 0) entry.indexOf(LEGACY_SEP) else index
        }

        /** Splits a record into (key, value); cuts at the first separator. */
        fun splitEntry(entry: String): Pair<String, String>? {
            val index = separatorIndex(entry)
            return if (index <= 0) null else entry.substring(0, index) to entry.substring(index + 1)
        }

        /** Ends what lets AndroMac read sign-in codes (`Permission.CODES`). */
        private fun unlinkMacs(app: Context) {
            if (Build.VERSION.SDK_INT >= 33) runCatching {
                app.getSystemService(CompanionDeviceManager::class.java)?.run { myAssociations.forEach { disassociate(it.id) } }
            }
        }

        /**
         * Settings > Reset AndroMac: back to a fresh install. Stops the link, drops the clipboard
         * history and any update under way, deletes the identity key with its Keystore wrapping
         * key, every preferences file (pairing, settings, app tiers, update state) and the app's
         * cache and files, then starts the main screen as a new task and ends this process, so
         * nothing held in memory (the tier cache, the last update found, the link state) survives.
         * The Mac keeps its side of the pairing until the user forgets the phone there.
         * Main thread; does not return.
         */
        @SuppressLint("ApplySharedPref")    // commit(): the process ends before apply() would write
        fun resetEverything(activity: Activity) {
            val app = activity.applicationContext
            app.stopService(Intent(app, LinkService::class.java))
            FindPhone.restoreAlarmVolume(app)    // before its record goes with the prefs
            SystemBridge.endDnd(app)             // likewise
            SystemBridge.giveBackRinger(app)
            ClipHistory.clear()
            Updater.cancel(app)
            unlinkMacs(app)
            // Android keeps the theme itself, outside the prefs.
            if (Build.VERSION.SDK_INT >= 31) app.getSystemService(UiModeManager::class.java).setApplicationNightMode(UiModeManager.MODE_NIGHT_AUTO)
            runCatching { KeyStore.getInstance(KEYSTORE).apply { load(null) }.deleteEntry(WRAP_ALIAS) }
                .onFailure { Log.w(Link.TAG, "could not delete the wrapping key", it) }
            // Every file, not only "andromac".
            File(app.dataDir, "shared_prefs").list().orEmpty().map { it.removeSuffix(".xml") }.forEach {
                app.getSharedPreferences(it, Context.MODE_PRIVATE).edit().clear().commit()
                app.deleteSharedPreferences(it)
            }
            synchronized(LOCK) { listCache = null }
            modeCache = null
            listOf(app.cacheDir, app.filesDir).forEach { dir -> dir.listFiles()?.forEach { it.deleteRecursively() } }
            activity.startActivity(
                Intent(app, HomeActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
            )
            Runtime.getRuntime().exit(0)
        }

        /** At most [max] code points: `take` counts UTF-16 units and can split an emoji's surrogate pair. */
        fun clip(text: String, max: Int): String =
            if (text.codePointCount(0, text.length) <= max) text
            else text.substring(0, text.offsetByCodePoints(0, max))
    }
}
