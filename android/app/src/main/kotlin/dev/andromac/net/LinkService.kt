// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

package dev.andromac.net

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.WallpaperManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.widget.Toast
import dev.andromac.BuildConfig
import dev.andromac.core.Journal
import dev.andromac.R
import dev.andromac.core.Crypto
import dev.andromac.core.Link
import dev.andromac.core.MacPick
import dev.andromac.core.NetworkInfo
import dev.andromac.core.Protocol
import dev.andromac.core.ReconnectPolicy
import dev.andromac.core.Session
import dev.andromac.core.Store
import dev.andromac.core.OlderPeerException
import dev.andromac.core.UntrustedPeerException
import dev.andromac.feature.BatteryReporter
import dev.andromac.feature.CallAudio
import dev.andromac.feature.CallBridge
import dev.andromac.feature.ClipboardBridge
import dev.andromac.feature.CopyWatcher
import dev.andromac.feature.FileTransfer
import dev.andromac.feature.BluetoothPair
import dev.andromac.feature.FindPhone
import dev.andromac.feature.IconProvider
import dev.andromac.feature.LauncherApps
import dev.andromac.feature.MacPlayerCard
import dev.andromac.feature.MacWidget
import dev.andromac.feature.MediaBridge
import dev.andromac.feature.MirrorNotice
import dev.andromac.feature.NotificationRelay
import dev.andromac.feature.PhoneReport
import dev.andromac.feature.SettingsSync
import dev.andromac.feature.SmsBridge
import dev.andromac.feature.SystemBridge
import dev.andromac.ui.ClipHelperActivity
import dev.andromac.core.Version
import dev.andromac.ui.settings.currentVersion
import dev.andromac.ui.settings.updateInBackgroundIfDue
import dev.andromac.ui.settings.updateNow
import dev.andromac.ui.HomeActivity
import dev.andromac.ui.settings.followUpdateChannel
import dev.andromac.ui.settings.versionLabel
import org.json.JSONObject
import java.io.IOException
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.Socket
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Semaphore
import java.util.concurrent.TimeUnit

/**
 * The foreground service that owns the single long-lived link.
 *
 * Energy contract (PROTOCOL §6):
 *  - No periodic background jobs. Waiting uses a semaphore; network and user events interrupt
 *    the reconnect backoff. A live session blocks on reads.
 *  - While connected, the mDNS scan is off.
 *  - The read loop blocks; liveness comes from the Mac's ping plus SO_TIMEOUT.
 */
class LinkService : Service() {

    private lateinit var store: Store
    private val discovery by lazy { Discovery(this) }
    private lateinit var battery: BatteryReporter
    private lateinit var stopObservingShowMacBattery: () -> Unit
    private lateinit var clipboard: ClipboardBridge
    private lateinit var icons: IconProvider
    private lateinit var media: MediaBridge
    private lateinit var system: SystemBridge
    private lateinit var sms: SmsBridge
    private lateinit var calls: CallBridge

    /**
     * Wake-up signal for the link thread. A permit released by [wake] before the thread
     * reaches [await] is consumed there, so a wake-up racing the thread into the wait can no
     * longer be lost — the plain monitor this replaced dropped it and parked forever.
     */
    private val wakeups = Semaphore(0)
    @Volatile private var running = false
    @Volatile private var worker: Thread? = null
    /** The user started the pairing flow: turn this round's pin check into a SAS prompt. */
    @Volatile private var pairingRequested = false
    /** The Bonjour instance the user picked; pairing never dials a Mac nobody picked. */
    @Volatile private var pairTarget: String? = null

    private val netCallbacks = mutableListOf<ConnectivityManager.NetworkCallback>()
    /** The open session. If onDestroy does not close the socket, the read loop lives on for another 300 s. */
    @Volatile private var current: Session? = null
    /** Includes an in-progress TCP connect or handshake, so network loss can interrupt it too. */
    private data class BoundSocket(val socket: Socket, val network: Network?, val remote: Boolean = false)
    @Volatile private var connection: BoundSocket? = null

    /** Android did not let this start go to the foreground; see [onCreate]. */
    private var refused = false

    @Volatile private var adbProof: String? = null

    override fun onBind(intent: Intent?) = null

    /**
     * What `dumpsys activity service` prints, which Android runs only for adb and the system. The Mac
     * sent [adbProof] over the encrypted session: reading it back here, it knows that adb has reached
     * this phone and not something else at its address. It opens the phone's screen only then.
     */
    override fun dump(fd: java.io.FileDescriptor?, writer: java.io.PrintWriter, args: Array<out String>?) {
        adbProof?.let(writer::println)
    }

    override fun onCreate() {
        super.onCreate()
        store = Store(this)
        battery = BatteryReporter(this, store)
        clipboard = ClipboardBridge(this, store)
        icons = IconProvider(this)
        media = MediaBridge(this, store)
        system = SystemBridge(this, store)
        sms = SmsBridge(this, store)
        calls = CallBridge(this, store, sms.handler)
        createChannels()
        stopObservingShowMacBattery = store.observeShowMacBattery { noteConnected(); MacWidget.update(this) }
        // What the last process left up, also when this one is refused below.
        FileTransfer.clearStale(this)
        MacPlayerCard.clearStale(this)
        MirrorNotice.show(this, "")
        // Android restarts the service after killing the process (memory, a permission taken back), and
        // from the background refuses it the foreground unless battery use is unrestricted. That was
        // a crash with a dialog; now it stops, and the next start brings the link back.
        try {
            startForeground(FGS_ID, buildNotification(getString(R.string.fgs_starting), false))
        } catch (e: IllegalStateException) {
            Journal.i("link could not start: ${e.javaClass.simpleName}")
            refused = true
            return
        }
        android.os.Handler(mainLooper).postDelayed({ CopyWatcher.warnIfStuck(this) }, 20_000)
        // A process death during the 30 s alarm leaves the alarm stream pinned at maximum.
        FindPhone.restoreAlarmVolume(this)
        registerNetworkCallback()
        listenForKnock()
        Link.addListener(widgetRefresh)
    }

    /** The widgets show the name, the battery, whether it is connected and the song; the Mac's volume calls this too. */
    private val widgetRefresh: (Link.State) -> Unit = {
        MacWidget.watchSong(this)
        MacPlayerCard.refresh(this)
        val now = it to Link.macSong
        if (it !is Link.State.Connected || now != drawn) {
            drawn = now
            MacWidget.update(this)
        }
    }
    @Volatile private var drawn: Pair<Link.State, Protocol.MacSong?>? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (refused) {
            stopSelf()
            return START_NOT_STICKY
        }
        when (intent?.action) {
            ACTION_PAIR -> intent.getStringExtra(EXTRA_MAC)?.let {
                Link.endRest()
                pairTarget = it
                pairingRequested = true
                store.unpairKeepingSaved()   // only now: the loop never sees unpaired without a request
                notOurs.clear()              // "not ours" was measured against the old pin
                dropAttempt()                // pairing another Mac while connected to one, or looking for one
                restartLadder()
            }
            ACTION_CONNECT -> {
                Link.endRest()
                connectRequested = true
                // Explicit recovery must break a half-open read, not only wake the backoff wait.
                dropAttempt()
                restartLadder()
            }
            // Another saved Mac became the active one: drop the old link and dial the new pin.
            ACTION_SWITCH -> {
                Link.endRest()
                picked = true
                notOurs.clear()
                connectRequested = true
                dropAttempt()
                MacWidget.update(this)       // its name may be all that changes
                restartLadder()
            }
            // The home screen, the notification and the QS tile. Tells the Mac, then hangs up.
            ACTION_DISCONNECT -> {
                Link.rest()
                if (!Link.hangUp(JSONObject().put("t", Protocol.T_DISCONNECT))) {
                    val _ = runCatching { connection?.socket?.close() }
                }
                wake()
            }
            ACTION_RESUME -> if (!Link.isConnected) {
                Link.endRest()
                connectRequested = true
                store.autoConnectChanged = System.currentTimeMillis()
                Link.send(Protocol.autoConnect(true, store.autoConnectChanged))  // a Connect-now link
                restartLadder()
            }
        }
        // Opening the app or changing the auto-connect switch is a recovery event too.
        // Releasing a permit alone left discovery on an old failed-attempt rung.
        if (intent?.action == null && current == null) restartLadder()
        // Never start a second worker: a START_STICKY restart can arrive while the old
        // thread is still winding down, which used to produce two parallel connections.
        if (!running && worker?.isAlive != true) {
            running = true
            worker = Thread(::loop, "andromac-link").apply { isDaemon = true; start() }
        }
        wake()
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        stopObservingShowMacBattery()
        // The read blocks on the socket: running=false alone would not wake it for 300 s.
        dropAttempt()
        worker?.interrupt()
        wake()
        battery.stop()
        system.close()
        media.close()
        calls.close()        // before Messages, whose thread it runs on
        sms.close()
        val cm = getSystemService(ConnectivityManager::class.java)
        netCallbacks.forEach { val _ = runCatching { cm.unregisterNetworkCallback(it) } }
        screenReceiver?.let { val _ = runCatching { unregisterReceiver(it) } }
        knockSocket?.close()
        Link.detach()
        Link.setState(Link.State.Stopped)
        Link.removeListener(widgetRefresh)
        MacPlayerCard.refresh(this)
        super.onDestroy()
    }

    // ---------------------------------------------------------------- connection loop

    private val backoff = longArrayOf(1_000, 2_000, 5_000, 15_000, 60_000, 300_000)
    @Volatile private var backoffIndex = 0
    /** Monotonic time of the last ladder reset; the flap guard in `onAvailable` reads it. */
    @Volatile private var lastLadderReset = 0L
    /** Failed dial attempts since the last network event, pairing request or live link. */
    @Volatile private var attempt = 0
    /** The last [connect] failed with a refusal: the host is up, the port is closed. */
    private var lastConnectRefused = false
    /** The cached address that has already been refused once; a second refusal does not browse. */
    private var refusedEndpoint: String? = null
    /**
     * Macs on this network that proved they are somebody else's ([MacPick.Peer.id]). They are
     * not dialled again until the network changes or a new pairing starts. Memory only.
     */
    private val notOurs: MutableSet<String> = ConcurrentHashMap.newKeySet()
    private var notOursNet: String? = null

    /** Where the hybrid handshake went unanswered since this service started: an AndroMac before 2.0, or macOS before 26. */
    private val classicOnly = mutableSetOf<String>()
    /**
     * The user chose this Mac from the list: no other saved one is dialled in its place until it
     * has answered or the network changes.
     */
    @Volatile private var picked = false
    /** A tap on "Connect now" that no dial has used yet. */
    @Volatile private var connectRequested = false
    /** The dial in hand was a "Connect now"; its hello says so (PROTOCOL §3). */
    @Volatile private var dialRequested = false
    private var lastProbeKnock = 0L
    private var screenReceiver: BroadcastReceiver? = null

    // Bind Bonjour dials to an available LAN, even if cellular is the default route.
    private val lanNetworks: MutableSet<Network> = ConcurrentHashMap.newKeySet()
    // Discover the VPN even when its underlying network is cellular.
    private val vpnNetworks: MutableSet<Network> = ConcurrentHashMap.newKeySet()

    /** False if the network callback could not be registered: then nothing is gated on it. */
    @Volatile private var watchingNetworks = false

    /**
     * The Mac said it is going to sleep. Until the network changes, the screen comes on or a
     * session comes up, the ladder stays at its ceiling. Discovery remains bounded but is not
     * disabled forever: a Mac can wake with a new port after a relaunch.
     */
    @Volatile private var macAsleep = false

    /** The LAN to bind to: the default network when it is one, otherwise any. */
    private fun lanNetwork(): Network? {
        val active = getSystemService(ConnectivityManager::class.java).activeNetwork
        return active?.takeIf { it in lanNetworks } ?: lanNetworks.firstOrNull()
    }

    /** The last text on the ongoing notification: an unchanged one is not re-posted every cycle. */
    private var lastNote: Pair<String, Boolean>? = null

    /** Ends the link, and whatever is being tried for one: a search takes up to 8 s and a dial from outside 15. */
    private fun dropAttempt() {
        current?.close()
        val _ = runCatching { connection?.socket?.close() }
        discovery.skip()
        Remote.cancel()
    }

    /** A user request or a network event counts as a fresh start: ladder at 1 s, browse next. */
    private fun restartLadder() {
        macAsleep = false
        backoffIndex = 0
        attempt = 0
        wake()
    }

    private fun loop() {
        val (priv, pub) = store.identity()

        reconnect@ while (running) {
            // A pairing that came to nothing goes back to the Mac it was to replace.
            if (!store.isPaired && !pairingRequested && !store.restorePreviousMac()) {
                Link.setState(Link.State.Stopped)
                note(getString(if (store.forgottenBy != null) R.string.mac_forgot_phone else R.string.fgs_no_pair))
                SystemBridge.endDnd(this)
                await(0)                     // indefinite: wakes when the user starts pairing
                continue
            }
            // Paired here and not yet let in: the Mac may still wait for its own click (PROTOCOL §3).
            val finishing = picked && store.pairedKey?.let(store::secretOf) == null
            if (store.isPaired && !store.autoConnect && !connectRequested && !pairingRequested && !finishing) Link.rest()
            if (Link.resting && store.isPaired) {
                Link.setState(Link.State.Stopped)
                note(getString(R.string.state_disconnected))
                SystemBridge.endDnd(this)
                await(0)                     // until Connect, here or on the Mac
                continue
            }
            if (watchingNetworks && lanNetworks.isEmpty() && vpnNetworks.isEmpty() && !remoteReady()) {
                Link.setState(Link.State.Searching)
                note(getString(R.string.onboarding_step2_none))
                Link.waiting = true
                SystemBridge.endDnd(this)
                await(0)                     // indefinite: the network callback wakes it
                continue
            }
            followNetwork()
            dialRequested = connectRequested
            connectRequested = false         // one attempt per request

            // A fresh start; a later rung of the ladder tries without saying so.
            if (backoffIndex == 0) Link.waiting = false
            Link.setState(Link.State.Searching)
            note(getString(if (store.isPaired) R.string.state_waiting_mac else R.string.state_connecting))

            val expectedKey = store.pairedKey
            for (dialed in dial()) {
                val (socket, peerName, peer, otherPeers) = dialed
                val suite = if (addressOf(socket) in classicOnly) Crypto.Suite.CLASSIC else Crypto.Suite.HYBRID
                try {
                    socket.use { s ->
                        s.soTimeout = HANDSHAKE_TIMEOUT_MS
                        // Numeric addresses and DNS are only hints. Every paired dial checks the pin.
                        val session = Session.connect(s, priv, pub, peerName, suite, store::secretOf) { claimed ->
                            // Someone in between could have cut the hybrid attempt short.
                            if (suite == Crypto.Suite.CLASSIC && store.isHybrid(claimed)) {
                                classicOnly -= addressOf(s)
                                throw IOException("a Mac that knows ML-KEM answered without it")
                            }
                            if (mayTake(claimed)) claimed else expectedKey
                        }
                        if (!expectedKey.contentEquals(store.pairedKey)) return@use
                        // Another saved Mac, which has proven its key by now.
                        store.otherMac(session.peerStaticPub)?.let(store::activate)
                        s.soTimeout = READ_TIMEOUT_MS
                        pairingRequested = false
                        pairTarget = null
                        Link.macSeenOnNetwork = true
                        val remote = connection?.remote == true
                        Link.isRemote = remote
                        val host = s.inetAddress.hostAddress.orEmpty().takeUnless { remote }
                        val endpoint = host?.let { NetworkInfo.Endpoint(it, s.port).toString() }
                        refusedEndpoint = null
                        // Reached over a VPN, the LAN this phone is on says nothing about the Mac's.
                        val onLan = connection?.network?.let { it in lanNetworks } == true
                        store.seenMac(session.peerStaticPub, host, endpoint, if (onLan) networkKey() else null)
                        if (suite == Crypto.Suite.HYBRID) store.rememberHybrid(session.peerStaticPub)
                        serve(session, peerName, s, suite)
                        // An asleep Mac, or one left for another, sends no "off" any more. A short drop waits for it.
                        if (macAsleep || !session.peerStaticPub.contentEquals(store.pairedKey)) SystemBridge.endDnd(this)
                        store.seenMac(session.peerStaticPub, host)
                    }
                    // Restart the ladder only once the Mac's hello admitted the link.
                    if (!Link.resting) {
                        if (macAsleep) backoffIndex = backoff.lastIndex
                        sleepBackoff()
                    }
                    continue@reconnect
                } catch (e: UntrustedPeerException) {
                    if (!expectedKey.contentEquals(store.pairedKey)) continue@reconnect
                    // A saved Mac that is not the one to dial here ([mayTake]).
                    if (store.otherMac(e.peerStaticPub) != null) { peer?.let { notOurs += it.id }; continue }
                    // A stale IP can belong to anyone. Only Bonjour supplies the name used for key-change warnings.
                    if (e.pinMismatch && peer == null) continue
                    if (e.pinMismatch && peer != null && MacPick.skipOnMismatch(peer, store.pairedName, otherPeers)) {
                        notOurs += peer.id
                        continue
                    }
                    pairingRequested = false
                    pairTarget = null
                    if (!e.pinMismatch) notOurs.clear()
                    wakeups.drainPermits()       // a wake left from before the question is no answer to it
                    Link.setState(
                        if (e.pinMismatch) Link.State.KeyChanged(e.peerName, e.sas)
                        else Link.State.NeedsPairing(e.peerStaticPub, e.peerName, e.sas, suite == Crypto.Suite.HYBRID, peer?.shape ?: Protocol.MacShape.NOTCH)
                    )
                    note(
                        if (e.pinMismatch) getString(R.string.fgs_key_changed)
                        else getString(R.string.fgs_waiting, e.sas)
                    )
                    await(0)
                    continue@reconnect
                } catch (e: OlderPeerException) {
                    classicOnly += addressOf(socket)
                    connectRequested = connectRequested || dialRequested
                    attempt = 0
                    continue@reconnect           // once per address: the next dial goes without ML-KEM
                } catch (e: IOException) {
                    Journal.i("connection failed: ${e.message}")
                } catch (e: Exception) {
                    Journal.w("unexpected connection error", e)
                } finally {
                    if (connection?.socket === socket) connection = null
                }
                if (!running || !expectedKey.contentEquals(store.pairedKey) || connectRequested) continue@reconnect
            }
            if (pairingRequested && attempt >= PAIR_ATTEMPTS) {
                pairingFailed()
                continue
            }
            if (store.isPaired || pairingRequested) sleepBackoff()
        }
    }

    private fun pairingFailed() {
        val mac = pairTarget
        pairingRequested = false
        pairTarget = null
        if (mac != null) mainExecutor.execute { Toast.makeText(this, getString(R.string.pair_failed, mac), Toast.LENGTH_LONG).show() }
    }

    /** Every way in through [Remote] ends on this phone, so those share one entry. */
    private fun addressOf(socket: Socket) = socket.inetAddress?.hostAddress.orEmpty()

    private data class Dial(
        val socket: Socket, val name: String, val peer: MacPick.Peer? = null,
        val otherPeers: List<MacPick.Peer> = emptyList(),
    )

    /** A full attempt, including pin checks before moving on to the next address. */
    private fun dial() = sequence {
        val lan = lanNetwork()
        val cm = getSystemService(ConnectivityManager::class.java)
        val active = cm.activeNetwork
        val vpn = active?.takeIf { it in vpnNetworks } ?: vpnNetworks.firstOrNull()
        val knownLAN = onMacNetwork()
        networkKey().let {
            if (it != notOursNet) {
                notOurs.clear()
                if (notOursNet != null) picked = false
                notOursNet = it
            }
        }
        val mac = store.activeMac
        val name = store.pairedName
        val cached = store.lastEndpoint ?: mac?.endpoint
        // A LAN endpoint on another Wi-Fi may be a stranger's address. A VPN can route it correctly.
        val includeLast = knownLAN || vpn != null
        val direct = NetworkInfo.dialOrder(mac?.manualAddress, cached, mac?.addresses, includeLast, knockedFrom)
        knockedFrom = null
        val last = cached?.takeIf { includeLast }?.let(NetworkInfo::parseLastEndpoint)
        val useDefaultRoute = vpn != null
        val tried = mutableSetOf<Pair<InetAddress, Int>>()
        var refused = false
        for (endpoint in direct) {
            if (!running || connectRequested) return@sequence
            if (pairingRequested && pairTarget != null) break
            val port = endpoint.port ?: continue
            val hosts = runCatching {
                if (useDefaultRoute || lan == null) InetAddress.getAllByName(endpoint.host)
                else lan.getAllByName(endpoint.host)
            }.getOrNull() ?: continue
            for (host in hosts) {
                if (!tried.add(host to port)) continue
                val socket = connect(host, port, vpn ?: lan, bind = !useDefaultRoute)
                if (socket != null) yield(Dial(socket, name))
                if (endpoint.identity() == last?.identity() && lastConnectRefused && cached != refusedEndpoint) {
                    refused = true
                }
                if (!running || connectRequested) return@sequence
            }
        }

        // On a network that is not the Mac's there is nothing to browse for first.
        if (!knownLAN || lan == null) remote(name)?.let { yield(it) }
        if (!running || connectRequested) return@sequence

        // Keep the existing mDNS schedule and immediate browse on the first cached-port refusal.
        val scheduled = ReconnectPolicy.shouldBrowse(cached != null, attempt, knownLAN)
        attempt++
        if ((lan == null && watchingNetworks) || (!scheduled && !refused)) return@sequence
        if (refused && !scheduled) refusedEndpoint = cached
        val target = pairTarget.takeUnless { store.isPaired }
        val settle = if (target != null) 0L else PAIRED_SETTLE_MS
        val others = if (away()) store.savedMacs.map { it.name } else emptyList()
        val peers = discovery.browse(settleMs = settle) { found ->
            if (target != null) found.any { it.service == target }
            else found.any { it.id !in notOurs && (name.isEmpty() || it.name == name || it.name in others) }
        }
        // Something else was asked for meanwhile: this search found nothing out.
        if (discovery.skipped) return@sequence
        Link.macSeenOnNetwork = peers.isNotEmpty()
        // Another Mac was picked while this one was looked for: that request is not this one's to end.
        if (target != null && pairTarget != target) return@sequence
        if (target != null && peers.none { it.service == target }) {
            pairingFailed()
            Link.setState(Link.State.Stopped)
            return@sequence
        }
        val ordered = MacPick.dialOrder(peers, name, notOurs, target)
        for ((index, peer) in ordered.withIndex()) {
            if (!running || connectRequested) return@sequence
            // A known Bonjour name can diagnose a changed pin even if its cached IP was tried.
            connect(peer.host, peer.port, lan)?.let {
                yield(Dial(it, peer.name, peer, ordered.subList(index + 1, ordered.size)))
            }
        }
        // The phone is home and the Mac is not. As seldom as the browse: most often it only sleeps.
        if (knownLAN && lan != null) remote(name)?.let { yield(it) }
    }

    /** The Mac offers a way in from other networks, and this phone has one to go out on. */
    private fun remoteReady() = store.remoteMac != null &&
        getSystemService(ConnectivityManager::class.java).activeNetwork != null

    private fun remote(name: String): Dial? {
        if (!running || connectRequested || pairingRequested || !remoteReady()) return null
        val mac = store.remoteMac ?: return null
        val socket = Remote.dial(this, mac, store.identity().first) ?: return null
        connection = BoundSocket(socket, null, remote = true)
        return Dial(socket, name)
    }

    private fun connect(host: InetAddress, port: Int, network: Network?, bind: Boolean = true): Socket? {
        lastConnectRefused = false
        if (!running) return null
        val socket = Socket()
        return try {
            connection = BoundSocket(socket, network)
            // A VPN that nothing may go around refuses this. If it lets the local network through, the usual way gets there.
            if (bind) try { network?.bindSocket(socket) } catch (e: IOException) { if (vpnNetworks.isEmpty()) throw e }
            socket.tcpNoDelay = true
            socket.keepAlive = true
            socket.connect(InetSocketAddress(host, port), CONNECT_TIMEOUT_MS)
            socket
        } catch (e: IOException) {
            // The message holds the address.
            val why = (e.cause as? android.system.ErrnoException)?.let { android.system.OsConstants.errnoName(it.errno) }
            Journal.i("could not connect (${why ?: e.javaClass.simpleName}, ${if (host is java.net.Inet6Address) "IPv6" else "IPv4"})")
            lastConnectRefused = ReconnectPolicy.isRefusal(e)
            val _ = runCatching { socket.close() }
            if (connection?.socket === socket) connection = null
            null
        }
    }

    /**
     * The Mac's first message in a session without ML-KEM, for which this phone has said no more than its
     * hello. Null when that was all: the Mac knows ML-KEM after all, so somebody dropped the first
     * attempt, by chance or not, or it did not let this phone in. The next dial tries ML-KEM again.
     */
    private fun firstWithoutKem(session: Session, socket: Socket, hello: JSONObject): JSONObject? {
        socket.soTimeout = HANDSHAKE_TIMEOUT_MS
        val first = try {
            session.send(hello)
            session.receive()
        } catch (e: Exception) {
            Journal.i("no hello from the Mac: ${e.message}")
            null
        }
        socket.soTimeout = READ_TIMEOUT_MS
        val isHello = first?.optString("t") == Protocol.T_HELLO
        if (isHello && first.optInt("handshake") < Crypto.Suite.HYBRID.version) return first
        classicOnly -= addressOf(socket)
        if (isHello) {
            store.rememberHybrid(session.peerStaticPub)
            backoffIndex = 0
        } else if (first != null) handle(first, session)
        return null
    }

    private fun serve(session: Session, peerName: String, socket: Socket, suite: Crypto.Suite) {
        current = session
        // A Connect now tapped while this dial was under way counts for it, and is used up by it.
        val connect = dialRequested || connectRequested
        connectRequested = false
        val phone = Protocol.Device(Build.MANUFACTURER, marketName() ?: Build.MODEL, Build.VERSION.RELEASE, Build.VERSION.SECURITY_PATCH, wallpaperColors())
        // The hello is queued before the link is published, so it is the first thing the Mac reads.
        // Through the send queue, like everything else: a direct write from this read thread would
        // wait on the session lock while the queue is mid-chunk, and a Mac blocked writing to us
        // at the same moment would never be read (both sides stuck on a full socket buffer).
        val hello = Protocol.hello(store.deviceName, currentVersion().toString(), phone, true, store.autoConnectChanged, connect, play = BuildConfig.FROM_PLAY)
        val classic = suite == Crypto.Suite.CLASSIC
        val first = if (classic) firstWithoutKem(session, socket, hello) else null
        if (classic && first == null) { current = null; return }
        Link.attach(session, if (classic) null else hello)
        Link.waiting = false
        Link.setState(Link.State.Connected(peerName))
        Journal.i("connected${if (Link.isRemote) " from outside" else ""}")
        noteConnected()
        android.os.Handler(mainLooper).post { updateInBackgroundIfDue(store) }
        SettingsSync.push(store)
        battery.start()
        media.start()
        system.start()
        sms.start()
        calls.start()
        CallAudio.linked(this)
        NotificationRelay.pushExisting()
        FileTransfer.onSessionStarted(this)

        try {
            first?.let { handle(it, session) }
            while (running) {
                val msg = try {
                    session.receive()
                } catch (e: java.net.SocketTimeoutException) {
                    // The Mac pings every 240 s and READ_TIMEOUT sits above that. Silence means a dead link.
                    Journal.i("silence timeout, will reconnect")
                    break
                }
                Link.heard()
                handle(msg, session)
            }
        } catch (e: Exception) {
            Journal.i("session ended: ${e.message}")
        } finally {
            current = null
            battery.stop()
            media.stop()
            system.stop()
            sms.stop()
            calls.stop()
            // If the link dropped, no second message will ever arrive to silence the alarm.
            FindPhone.stop(this)
            // Its Stop would reach nobody; the Mac says it again when it is back.
            MirrorNotice.show(this, "")
            CallAudio.unlinked(this)
            // Nothing is resumed: temporary files go; files not started wait for the next session.
            FileTransfer.onSessionEnded(this)
            Link.detach()
            session.close()
            // No longer Connected while the loop waits out its next rung: the screen and the
            // notification kept offering Disconnect for a link that was gone.
            if (running) {
                Link.setState(Link.State.Searching)
                note(getString(R.string.state_waiting_mac))
            }
        }
    }

    private fun handle(msg: JSONObject, session: Session) {
        val t = msg.optString("t")
        if (t.startsWith("file_")) { FileTransfer.handle(this, msg); return }
        when (t) {
            Protocol.T_MAC_ADDRESSES -> Protocol.readMacAddresses(msg)?.let {
                store.rememberMacAddresses(session.peerStaticPub, it)
            }
            Protocol.T_REMOTE -> Protocol.readRemote(msg)?.let {
                store.rememberRemote(session.peerStaticPub, it)
                // Answered only while it is on there, so a Mac that never offers it never loads iroh here.
                if (it.id != null) Remote.id(store)?.let { id -> Link.send(Protocol.Remote(id, null).json()) }
            }
            // Disconnect clicked on the Mac: it stays down here just as after a tap here.
            Protocol.T_DISCONNECT -> {
                Link.rest()
                session.close()
            }
            // Forgotten on the Mac. Not a Disconnect: another saved Mac is dialled at once.
            Protocol.T_UNPAIRED -> {
                store.forgottenBy(session.peerStaticPub)
                session.close()
                restartLadder()
                MacWidget.update(this)
            }
            Protocol.T_SLEEP -> {
                macAsleep = true
                wakeups.drainPermits()       // a wake left from before is no reason to dial a Mac that goes to sleep
                session.close()              // the read below ends, and the loop parks at the ceiling
            }
            Protocol.T_MAC_BATTERY -> {
                val state = Link.state as? Link.State.Connected ?: return
                val battery = Protocol.readMacBattery(msg) ?: return
                Link.setState(state.copy(macBattery = battery))
                store.keepMacBattery(battery)
                noteConnected()
            }
            Protocol.T_MAC_SYSTEM -> Link.heardSystem(Protocol.readMacSystem(msg))
            Protocol.T_PONG -> {
                Link.pongReceived()
                NotificationRelay.arrived()
            }
            Protocol.T_PING -> {
                // The ping already woke the Wi-Fi radio: a held-back battery report rides along.
                battery.flush()
                Link.send(Protocol.pong())
            }
            Protocol.T_CLIPBOARD -> clipboard.receiveFromMac(msg.optString("text"), msg.optBoolean("sensitive"))
            Protocol.T_NOTIFICATION_ACTION -> NotificationRelay.runAction(
                msg.optString("id"), msg.optInt("action", -1), msg.optString("reply").ifEmpty { null },
            )
            Protocol.T_NOTIFICATION_DISMISS -> NotificationRelay.dismiss(msg.optString("id"))
            Protocol.T_ICON_REQUEST -> icons.sendIcon(msg.optString("pkg"))
            Protocol.T_APPS_REQUEST -> LauncherApps.send(this)
            Protocol.T_ADB_PROOF -> {
                val proof = msg.optString("proof").takeIf { it.matches(Regex("[0-9a-f]{64}")) }
                adbProof = proof
                if (proof == null) return
                val ports = runCatching {
                    ProcessBuilder("sh", "-c", "getprop service.adb.tcp.port; getprop persist.adb.tcp.port").start().inputStream.bufferedReader().use { it.readText() }
                }.getOrNull()
                Link.send(Protocol.adbProof(proof, Protocol.plainAdb(Build.VERSION.SDK_INT, ports)))
            }
            Protocol.T_APP_MODE -> NotificationRelay.applyMode(
                msg.optString("pkg"), msg.optInt("mode", -1),
            )
            Protocol.T_FIND_PHONE -> FindPhone.start(this)
            Protocol.T_MIRROR -> MirrorNotice.show(this, msg.optString("shows"))
            Protocol.T_BT_PAIR -> BluetoothPair.request(this, msg.optString("addr"), store.pairedName)
            // A `thread` that is not a number is no conversation at all: nothing to answer.
            Protocol.T_SMS_REQUEST -> when (val thread = msg.opt("thread")) {
                null -> sms.request(null)
                is Number -> sms.request(thread.toLong())
                else -> Unit
            }
            Protocol.T_SMS_SEND -> sms.send(this, msg.optString("id"), msg.optString("to"), msg.optString("body"))
            Protocol.T_CALLS_REQUEST -> calls.request(msg.optString("list"))
            Protocol.T_MEDIA_CONTROL -> media.control(
                msg.optString("cmd"), msg.optString("action").ifEmpty { null }, msg.optLong("position", -1),
            )
            Protocol.T_SYSTEM_CONTROL -> system.control(msg)
            Protocol.T_REPORT -> Link.send(JSONObject().put("t", Protocol.T_REPORT).put("text", PhoneReport.text(this, versionLabel())))
            Protocol.T_CALL_AUDIO -> CallAudio.control(this, msg)
            Protocol.T_CLIPBOARD_REQUEST -> clipboard.macAskedForClipboard()
            // The Mac's user asked to update this phone: check now and install as the daily check
            // would, confirming through the notification when the system asks.
            Protocol.T_UPDATE_NOW -> mainExecutor.execute { updateNow(store) }
            Protocol.T_SETTINGS -> SettingsSync.merge(store, msg)
            Protocol.T_UPDATE_CHANNEL -> (msg.opt("nightly") as? Boolean)?.let {
                mainExecutor.execute { followUpdateChannel(it, store) }
            }
            Protocol.T_HELLO -> {
                // The Mac let us in: this is a working link, so the next drop starts the ladder over.
                macAsleep = false
                backoffIndex = 0
                attempt = 0
                picked = false
                store.pairedName = Store.clip(msg.optString("name", store.pairedName), 64)
                store.macShape = Protocol.MacShape.of(msg.optString("shape"))
                Link.macVersion = Version.find(msg.optString("app").take(40))
                if (session.suite == Crypto.Suite.HYBRID) Protocol.readSecret(msg)?.let { store.rememberSecret(session.peerStaticPub, it) }
                val caps = msg.optJSONArray("caps")
                Link.macControllable = caps != null && (0 until caps.length()).any { caps.opt(it) == "mac_control" }
                Link.setState(Link.State.Connected(store.pairedName))
                noteConnected()
            }
            else -> Unit                     // unknown type: ignore silently (forward compatibility)
        }
    }

    // ---------------------------------------------------------------- sleep / wake

    /**
     * Wait before the next attempt. The ladder tops out at 300 s, which is right for a phone in a
     * pocket, and wrong for one in the hand: with the screen on, the Wi-Fi radio is awake anyway
     * and a SYN to the cached address costs nothing, so the ceiling drops to 60 s. The
     * notification keeps its state text: a countdown there was noise, and it wakes nothing.
     */
    private fun sleepBackoff() {
        // Away from the Mac's network with no VPN to reach it: retrying only spends battery. Wait
        // for a network change, the Mac's knock or the app being opened instead (PROTOCOL §6.4).
        if (store.macNetwork != null && lanNetworks.isNotEmpty() && vpnNetworks.isEmpty() && !onMacNetwork() && !remoteReady()) {
            Journal.i("not on the Mac's network; waiting for a change")
            Link.waiting = true
            SystemBridge.endDnd(this)
            await(0)
            return
        }
        var ms = backoff[backoffIndex.coerceAtMost(backoff.lastIndex)]
        if (backoffIndex < backoff.lastIndex) backoffIndex++
        // The short ceiling is for "the Mac was just opened, the phone is in my hand". It only
        // makes sense on the network the Mac was last reached on.
        if (lanNetworks.isNotEmpty() && onMacNetwork() && getSystemService(PowerManager::class.java).isInteractive) {
            ms = ms.coerceAtMost(SCREEN_ON_CEILING_MS)
        }
        if (ms >= 15_000) Link.waiting = true
        await(ms)
    }

    /** Waits up to [ms] (0 = until woken). Returns immediately if a [wake] already arrived. */
    private fun await(ms: Long) {
        val _ = runCatching {
            if (ms <= 0) wakeups.acquire() else wakeups.tryAcquire(ms, TimeUnit.MILLISECONDS)
        }
        wakeups.drainPermits()          // a burst of wake-ups is still just one wake-up
    }

    private fun wake() {
        wakeups.release()
    }

    /** Retry the moment the network comes back — an event instead of polling. PROTOCOL §6.4 */
    private fun registerNetworkCallback() {
        val cm = getSystemService(ConnectivityManager::class.java)
        // NET_CAPABILITY_INTERNET is deliberately NOT requested: on LAN-only and captive
        // portal networks that capability never arrives, the callback never fires, and
        // recovery would fall back to the 300 s ceiling. Cellular is left out as well: waking
        // up on mobile data would only buy a wasted mDNS scan.
        val req = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .addTransportType(NetworkCapabilities.TRANSPORT_ETHERNET)
            .build()
        val vpnRequest = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_VPN)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
            .build()

        fun watch(request: NetworkRequest, networks: MutableSet<Network>): Boolean {
            val addressed = mutableSetOf<Network>()
            val callback = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    val first = lanNetworks.isEmpty() && vpnNetworks.isEmpty()
                    networks += network
                    // An indefinite wait must wake even when the flap guard suppresses a reset.
                    if (first) wake()
                    onEvent()
                }

                override fun onLost(network: Network) {
                    networks -= network
                    addressed -= network
                    val lost = connection?.takeIf { it.network == network }
                    if (lost != null) {
                        val _ = runCatching { lost.socket.close() }
                        restartLadder()
                    } else if (lanNetworks.isEmpty() && vpnNetworks.isEmpty()) {
                        wake()
                    }
                }

                override fun onLinkPropertiesChanged(network: Network, properties: android.net.LinkProperties) {
                    // DHCP or the tunnel address may arrive after onAvailable.
                    if (network in networks && properties.linkAddresses.any {
                            !it.address.isLinkLocalAddress
                        } && addressed.add(network)
                    ) {
                        // Home again: the short way instead of the one through the internet.
                        connection?.takeIf { it.remote && network in lanNetworks && onMacNetwork() }
                            ?.let { val _ = runCatching { it.socket.close() } }
                        if (current == null || connection?.remote == true) onEvent()
                    }
                }
            }
            return runCatching {
                cm.registerNetworkCallback(request, callback)
                netCallbacks += callback
            }.isSuccess
        }
        val lanWatched = watch(req, lanNetworks)
        val vpnWatched = watch(vpnRequest, vpnNetworks)
        watchingNetworks = lanWatched && vpnWatched
        // Mobile data coming up matters only to [Remote].
        val internet = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                if (current == null && store.remoteMac != null) onEvent()
            }
        }
        if (runCatching { cm.registerDefaultNetworkCallback(internet) }.isSuccess) netCallbacks += internet

        // Picking the phone up is the other event worth a dial: "Mac started later" is the
        // common case, and the user should not wait out a 300 s ceiling with the phone in hand.
        val screen = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                MacWidget.watchSong(context)
                MacPlayerCard.refresh(context)
                if (intent.action == Intent.ACTION_SCREEN_OFF) return
                // Connected: a battery report held back while the screen was off goes out now.
                if (current != null) battery.flush()
                // Only where the Mac was last seen: at the office every unlock would otherwise
                // cost a SYN and an 8 s browse.
                else if (store.isPaired && lanNetworks.isNotEmpty() && onMacNetwork()) onEvent()
                // Elsewhere each try is a dial over the internet, and most often the Mac sleeps: one, now and then.
                else if (store.isPaired && remoteReady() && SystemClock.elapsedRealtime() - lastAwayTry >= AWAY_TRY_MS) {
                    lastAwayTry = SystemClock.elapsedRealtime()
                    wake()
                }
            }
        }
        screenReceiver = screen
        registerReceiver(screen, IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_USER_PRESENT)
        })
    }

    /** The last try from outside for which picking the phone up was the reason. */
    private var lastAwayTry = -AWAY_TRY_MS

    private var knockSocket: DatagramSocket? = null
    /** Where the Mac last called from, for the next dial. Only a hint, as every address: the pin decides. */
    @Volatile private var knockedFrom: String? = null

    /**
     * PROTOCOL §1 knock: the Mac sends one UDP datagram to the phone's last address when its
     * listener comes up (launch, wake, network change). "Mac opened later" with the phone in a
     * pocket used to wait out the 300 s ceiling, and up to 20 min when the Mac's address moved.
     * A blocked receive sets no timer; a packet only restarts the ladder, under the flap guard,
     * so a stranger sending knocks gets at most one dial every 10 s.
     */
    private fun listenForKnock() {
        val socket = runCatching { DatagramSocket(Protocol.KNOCK_PORT) }
            .onFailure { Journal.i("knock port unavailable: ${it.message}") }
            .getOrNull() ?: return
        knockSocket = socket
        Thread({ knockLoop(socket) }, "andromac-knock").apply { isDaemon = true; start() }
    }

    private fun knockLoop(socket: DatagramSocket) {
        val buf = ByteArray(64)
        var lastCall = 0L
        val packet = DatagramPacket(buf, buf.size)
        while (true) {
            packet.length = buf.size
            try { socket.receive(packet) } catch (_: IOException) { return }   // closed in onDestroy
            val text = String(buf, 0, packet.length)
            // Only the paired Mac can end a Disconnect, and each of its calls counts once.
            val call = if (packet.length > Protocol.KNOCK.length && NetworkInfo.isKnockSource(packet.address) && Link.resting)
                store.pairedKey?.let(store::secretOf)?.let {
                    Crypto.connectCallTime(buf.copyOf(packet.length), it, System.currentTimeMillis(), lastCall)
                } else null
            if (call != null) {
                lastCall = call
                Link.endRest()
                connectRequested = true
                restartLadder()
            }
            val knock = text == Protocol.KNOCK
            if ((knock || call != null) && NetworkInfo.isKnockSource(packet.address)) knockedFrom = packet.address.hostAddress
            // Connected here, unknown to the Mac: ping it, at most once per guard window.
            if (knock && NetworkInfo.isKnockSource(packet.address) && current != null &&
                SystemClock.elapsedRealtime() - lastProbeKnock >= FLAP_GUARD_MS) {
                lastProbeKnock = SystemClock.elapsedRealtime()
                Link.probeLink()
            }
            if (knock && NetworkInfo.isKnockSource(packet.address) && current == null && store.isPaired) onEvent()
        }
    }

    /**
     * Flap guard: a weak Wi-Fi link fires `onAvailable` several times in a row, and each event
     * used to restart the ladder at 1 s and dial again immediately. Once we are at the bottom of
     * the ladder, further events inside FLAP_GUARD_MS are ignored; a genuine return of the
     * network is still handled by the first one.
     */
    private fun onEvent() {
        val now = SystemClock.elapsedRealtime()
        if (backoffIndex == 0 && now - lastLadderReset < FLAP_GUARD_MS) return
        lastLadderReset = now
        restartLadder()                  // also clears macAsleep: a new network or the phone in hand
    }

    // ---------------------------------------------------------------- notification

    private fun createChannels() {
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(
                CHANNEL_STATUS, getString(R.string.channel_status),
                NotificationManager.IMPORTANCE_MIN,
            )
                .apply { setShowBadge(false) }
        )
        nm.createNotificationChannel(
            NotificationChannel(
                CHANNEL_CLIP, getString(R.string.clip_incoming_title),
                NotificationManager.IMPORTANCE_LOW,
            )
        )
    }

    /**
     * While connected, a "Send clipboard to Mac" action is added to the ongoing notification:
     * Android 10+ only exposes the clipboard to the focused app, so sending has to be
     * user-triggered; this is the second, always-visible route next to the QS tile.
     */
    private fun buildNotification(text: String, connected: Boolean): Notification {
        val open = PendingIntent.getActivity(
            this, 0,
            // The screen that is open, not another one on top of it with every tap.
            Intent(this, HomeActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val builder = Notification.Builder(this, CHANNEL_STATUS)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(getString(R.string.app_name))
            .setContentText(text)
            .setContentIntent(open)
            .setOngoing(true)
            .setShowWhen(false)
        if (connected) {
            val send = PendingIntent.getActivity(
                this, REQ_CLIP, ClipHelperActivity.getIntent(this),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            // The everyday action first; the rare Disconnect last, away from the thumb.
            builder.addAction(
                Notification.Action.Builder(
                    null as android.graphics.drawable.Icon?, getString(R.string.tile_clip), send,
                ).build()
            )
            builder.addAction(serviceAction(REQ_LINK, ACTION_DISCONNECT, R.string.disconnect))
        } else if (Link.resting) {
            builder.addAction(serviceAction(REQ_LINK, ACTION_CONNECT, R.string.connection_now))
        }
        return builder.build()
    }

    private fun serviceAction(req: Int, action: String, label: Int): Notification.Action {
        val pi = PendingIntent.getService(
            this, req, Intent(this, LinkService::class.java).setAction(action),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return Notification.Action.Builder(null as android.graphics.drawable.Icon?, getString(label), pi)
            // As in ConnectionTile.
            .apply { if (Build.VERSION.SDK_INT >= 31 && action == ACTION_DISCONNECT) setAuthenticationRequired(true) }.build()
    }

    /**
     * The current LAN, as "prefix/gateway" (`192.168.1.0/24/192.168.1.1`). Without the location
     * permission the Wi-Fi name is unreadable; this is the next best way to tell home from office.
     * Two networks that share both are treated as one, which is the old behaviour.
     */
    private fun networkKey(): String? {
        val lp = lanNetwork()
            ?.let { getSystemService(ConnectivityManager::class.java).getLinkProperties(it) } ?: return null
        val v4 = lp.linkAddresses.firstOrNull { it.address is java.net.Inet4Address } ?: return null
        val gateway = lp.routes.firstOrNull { it.isDefaultRoute && it.gateway is java.net.Inet4Address }
            ?.gateway?.hostAddress.orEmpty()
        return NetworkInfo.networkPrefix(v4.address.address, v4.prefixLength) + "/$gateway"
    }

    /** True while unknown too: before the first connection there is nothing to compare with. */
    private fun onMacNetwork(): Boolean {
        val known = store.macNetwork ?: return true
        return networkKey().let { it == null || it == known }
    }

    /**
     * Whether another saved Mac may take over: on a network that is not the active one's. On its own
     * network a sleeping Mac is waited for, or the phone would leave it for good every night.
     */
    private fun away() = !picked && !onMacNetwork()

    /**
     * Another Mac this phone is paired with, known by its key whatever its name, may answer in place
     * of the active one: the one just picked, or the one on a network where the active one is not.
     */
    private fun mayTake(key: ByteArray) = store.otherMac(key) != null && (pairingRequested || away())

    /**
     * Home and office: on the network of another saved Mac that one is dialled, without a trip to
     * the settings. Not while a VPN is up, over which the active one can be reached from anywhere.
     */
    private fun followNetwork() {
        if (picked || pairingRequested || vpnNetworks.isNotEmpty()) return
        val macs = store.savedMacs
        if (macs.size < 2) return
        val next = MacPick.follow(macs.map { MacPick.Saved(it.key, it.network, it.lastSeen) }, store.activeMacKey, networkKey()) ?: return
        store.activate(macs.first { it.key == next.key })
    }

    @Synchronized
    private fun noteConnected() {
        val state = Link.state as? Link.State.Connected ?: return
        note(store.macBatteryLabel(state) ?: getString(R.string.fgs_connected, state.peerName), connected = true)
    }

    @Synchronized
    private fun note(text: String, connected: Boolean = false) {
        if (lastNote == text to connected) return
        lastNote = text to connected
        getSystemService(NotificationManager::class.java)
            .notify(FGS_ID, buildNotification(text, connected))
    }

    companion object {
        const val ACTION_PAIR = "dev.andromac.PAIR"
        const val ACTION_CONNECT = "dev.andromac.CONNECT"
        /** Drop the link and turn auto-connect off, like the Mac's Disconnect. */
        const val ACTION_DISCONNECT = "dev.andromac.DISCONNECT"
        /** Auto-connect back on and dial now. */
        const val ACTION_RESUME = "dev.andromac.RESUME"
        /** The active Mac changed ([Store.activate]): drop the current link and dial it. */
        const val ACTION_SWITCH = "dev.andromac.SWITCH"
        /** With [ACTION_PAIR], required: the Bonjour instance name the user chose. */
        const val EXTRA_MAC = "mac"
        const val CHANNEL_STATUS = "status"
        const val CHANNEL_CLIP = "clipboard"
        private const val FGS_ID = 1
        private const val REQ_CLIP = 5
        private const val REQ_LINK = 6
        private const val CONNECT_TIMEOUT_MS = 5_000
        /** The Mac pings every 240 s (PROTOCOL §6.1); 300 s leaves slack. */
        private const val READ_TIMEOUT_MS = 300_000
        /** The handshake budget both sides enforce (PROTOCOL §3). */
        private const val HANDSHAKE_TIMEOUT_MS = 10_000
        /** A new Mac that does not answer this many rounds is given up; the one in use before returns, if any. */
        private const val PAIR_ATTEMPTS = 3
        /** Paired: how long to keep listening after the first Mac with our Mac's name answers. */
        private const val PAIRED_SETTLE_MS = 1_000L
        /** Repeated `onAvailable` events inside this window do not restart the ladder. */
        private const val FLAP_GUARD_MS = 10_000L
        private const val AWAY_TRY_MS = 5 * 60_000L
        /** The backoff ceiling while the screen is on; 300 s stays for a phone in a pocket. */
        private const val SCREEN_ON_CEILING_MS = 60_000L

        fun start(ctx: Context, action: String? = null, mac: String? = null) {
            val i = Intent(ctx, LinkService::class.java).apply {
                if (action != null) this.action = action
                if (mac != null) putExtra(EXTRA_MAC, mac)
            }
            ctx.startForegroundService(i)
        }

        /**
         * Also called when Android binds the notification listener or the copy watcher again. After an
         * update that happens every time, while MY_PACKAGE_REPLACED is sometimes lost: on a phone
         * (Android 17) the broadcast went to the process being killed and failed (onApplicationCleanupLocked).
         */
        fun startIfPaired(ctx: Context) {
            if (!Store(ctx).isPaired) return
            runCatching { start(ctx) }.onFailure { Journal.i("link could not start: ${it.message}") }
        }
    }

    /** The picture itself would need access to every file on the phone; its colours need nothing. */
    private fun wallpaperColors(): List<Int> = runCatching {
        getSystemService(WallpaperManager::class.java).getWallpaperColors(WallpaperManager.FLAG_SYSTEM)
    }.getOrNull()?.run { listOfNotNull(primaryColor, secondaryColor, tertiaryColor).map { it.toArgb() } }
        // One UI answers null: the system palette is made from the same picture.
        ?: if (Build.VERSION.SDK_INT >= 31) {
            listOf(android.R.color.system_accent1_700, android.R.color.system_accent1_400, android.R.color.system_accent3_300).map(::getColor)
        } else emptyList()

    /** "Galaxy A55" where One UI keeps it; "SM-A556B" tells its owner nothing. */
    private fun marketName(): String? =
        runCatching { Settings.Global.getString(contentResolver, "default_device_name") }.getOrNull()?.takeIf { it.isNotBlank() }
}
