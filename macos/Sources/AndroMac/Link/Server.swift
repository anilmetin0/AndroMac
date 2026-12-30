// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import CryptoKit
import Foundation
import IOKit.ps
import Network
import SystemConfiguration

/// Advertises itself over Bonjour, waits for the phones to connect, and maintains one session each.
/// docs/PROTOCOL.md §1 and §6.
actor Server {

    static let shared = Server()

    private let queue = DispatchQueue(label: "dev.andromac.net")
    private var listener: NWListener?
    private var addressWatch: SCDynamicStore?
    private var addressAnnouncement: MacAddresses?
    private var powerSource: CFRunLoopSource?
    // A key joins after hello. A nil value means no battery report has gone to that phone yet.
    private var batteryPeers: [String: MacBattery?] = [:]
    /// Every live session, keyed by the peer's device fingerprint (`PairedDevice.id`).
    ///
    /// The Mac is the listener, so holding several phones at once is natural at the socket level;
    /// what used to make it impossible was everything above it describing exactly one peer. Each
    /// entry owns its own read loop and its own ping timer, so one phone dropping cannot disturb
    /// another, and a reconnect replaces only its own row.
    private var sessions: [String: Session] = [:]
    private var pingTasks: [String: Task<Void, Never>] = [:]
    private var probeTasks: [String: Task<Void, Never>] = [:]
    private var probes: [String: UUID] = [:]
    private var serveTasks: [String: Task<Void, Never>] = [:]
    private var wakeObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?
    private var keychainRetry: Task<Void, Never>?

    /// A deliberate `stop()`. This flag distinguishes listener cancellations: if the user stopped
    /// us we do not restart, if the network or the OS cancelled us we do.
    private var stopping = false

    /// The number of connections still handshaking, not yet authenticated. Anyone on the network
    /// can connect; an unbounded number of pending handshakes would be a cheap resource drain.
    private var pendingHandshakes = 0
    private let maxPendingHandshakes = 4
    private let handshakeTimeout: Duration = .seconds(10)

    /// The port the listener was last ready on. A wake from sleep or a network change cancels the
    /// listener, and a fresh `.any` port each time left the phone dialling a closed port from its
    /// cached address. Reusing it keeps that one SYN working; `.any` again only if it is taken.
    private static let portKey = "listenerPort"
    private var preferredPort: NWEndpoint.Port? {
        get {
            let saved = UserDefaults.standard.integer(forKey: Self.portKey)
            return UInt16(exactly: saved).flatMap { $0 == 0 ? nil : NWEndpoint.Port(rawValue: $0) }
        }
        set { UserDefaults.standard.set(Int(newValue?.rawValue ?? 0), forKey: Self.portKey) }
    }
    /// The listener in hand asked for `preferredPort`: if it fails, the port is given up.
    private var onPreferredPort = false

    /// Listener rebuild delay; doubles on every failure, resets on .ready.
    private var restartDelay: Duration = .seconds(3)

    /// The time of the last pairing prompt. A prompt is shown at most once every 30 s so that a
    /// stranger cannot connect repeatedly and flood the user with alerts.
    private var lastPairingPrompt: Date?

    /// Keys the user has rejected in the pairing prompt, with how often and until when they are
    /// muted. Every rejection doubles the mute (1, 2, 4 … 60 min), an approval clears it. The
    /// pairing code is a fresh one-in-a-million guess per attempt, so this is not what keeps a
    /// MITM out; it keeps a stranger from turning the prompt into a nag and caps how many guesses
    /// anyone gets per hour. In memory only: a restart starts over.
    private var rejectedKeys: [Data: (count: Int, until: Date)] = [:]
    private var pairingAttempts = PairingAttempts()

    /// Phones already warned about in this session (`checkLowBattery`). Per device — one phone
    /// going flat must not silence the warning for the other.
    private var cycles = [String: ChargeCycle]()
    private var lowBatteryAlerted: Set<String> = []

    /// PROTOCOL §6.1 — ONLY the Mac sends the liveness probe; the phone sets up no timer.
    private let pingInterval: Duration = .seconds(240)

    // MARK: lifecycle

    func start() async {
        // A demo never goes on the air, whichever button (Retry, Forget all) asked for a restart.
        guard listener == nil, !DemoMode.isOn else { return }
        stopping = false
        installWakeObserver()
        let store = Store.shared
        _ = store.publicKey                            // triggers identity()

        // If the Keychain was denied, our identity is ephemeral. Going on the air would make the
        // phone see a pin mismatch and raise the CRITICAL "key has changed" alarm — that would
        // desensitise the user to a real MITM warning over a benign local error.
        if store.keychainDenied {
            await MainActor.run {
                AppState.shared.status =
                    .failed(String(localized: "Keychain access denied. Restart the app and allow it."))
            }
            return
        }
        // Locked at login: same reason, but it clears on its own, so look again shortly. One
        // retry at a time, and `stop()` cancels it, so a stop during the wait stays a stop.
        if store.keychainLocked {
            await MainActor.run { AppState.shared.status = .failed(String(localized: "Waiting for the Keychain to unlock")) }
            keychainRetry?.cancel()
            keychainRetry = Task {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled else { return }
                await self.start()
            }
            return
        }
        // The identity is in memory now, so the histories can be unsealed (a no-op once loaded).
        await MainActor.run {
            NotificationHistory.shared.load()
            ClipboardHistory.shared.load()
            FileHistory.shared.load()
        }

        var txt = NWTXTRecord()
        txt["v"] = "3"
        txt["n"] = store.deviceName
        txt["s"] = MacShape.current.rawValue

        let params = NWParameters.tcp
        params.includePeerToPeer = false          // no AWDL/peer-to-peer discovery
        params.allowLocalEndpointReuse = true     // the saved port again right after a restart
        (params.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options)?.noDelay = true

        do {
            let port = preferredPort
            let l = try NWListener(using: params, on: port ?? .any)
            onPreferredPort = port != nil
            l.service = NWListener.Service(
                name: store.deviceName, type: "_andromac._tcp", domain: nil, txtRecord: txt
            )
            l.newConnectionHandler = { [weak self] conn in
                Task { await self?.accept(conn) }
            }
            // Tagged with its own listener: a `.cancelled` from the one `stop()` just replaced
            // arrives after `start()` has built the next, and must not tear that one down too.
            l.stateUpdateHandler = { [weak self, weak l] state in
                Task { await self?.onListenerState(state, of: l) }
            }
            l.serviceRegistrationUpdateHandler = { [weak self, weak l] change in
                guard case .add = change else { return }
                Task { await self?.announced(by: l) }
            }
            registered = false
            listener = l
            if addressWatch == nil { addressWatch = NetworkInfo.watchAddresses(on: queue) }
            l.start(queue: queue)
        } catch {
            await MainActor.run { AppState.shared.status = .failed(error.localizedDescription) }
        }
    }

    /// `updateUI: false` only while the app is quitting: `applicationWillTerminate` blocks the
    /// main thread on a semaphore, so hopping to the MainActor from here would deadlock.
    func stop(updateUI: Bool = true) async {
        stopping = true
        if let addressWatch { SCDynamicStoreSetDispatchQueue(addressWatch, nil) }
        addressWatch = nil
        addressAnnouncement = nil
        keychainRetry?.cancel(); keychainRetry = nil
        if let sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver)
            self.sleepObserver = nil
        }
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        for task in pingTasks.values { task.cancel() }
        for task in probeTasks.values { task.cancel() }
        probeTasks.removeAll(); probes.removeAll()
        for task in serveTasks.values { task.cancel() }
        pingTasks.removeAll(); serveTasks.removeAll()
        // Out of the table before the first `await`, so a read loop ending meanwhile finds no row
        // of its own and does not run `closeSession` on top of this.
        batteryPeers.removeAll()
        stopWatchingBattery()
        let closing = sessions
        sessions.removeAll()
        for id in closing.keys { Store.shared.updateDevice(id: id) { $0.lastSeen = Date() } }
        for session in closing.values { await session.close() }
        listener?.stateUpdateHandler = nil
        listener?.newConnectionHandler = nil
        listener?.cancel(); listener = nil
        // Not on the main actor, so this runs on quit too: no poll outlives the sessions.
        await ClipboardWatcher.shared.stopWatching()
        // The hop is skipped on quit: the main thread is blocked waiting for this call, so a
        // hop to it never returns and every quit used to sit out the full 2 s timeout.
        if updateUI {
            await MainActor.run {
                AppState.shared.macEndpoints = []
                for id in closing.keys {
                    FileTransfer.shared.sessionEnded(id)
                    NotificationHistory.shared.disconnected(id)
                }
                AppState.shared.devices.removeAll()
                AppState.shared.status = .stopped
            }
        }
    }

    /// After the user decided on a pairing prompt: wait for the phone, it will reconnect on its
    /// own. A rejection mutes that key for a growing while (see `rejectedKeys`).
    func rearm(key: Data, approved: Bool) async {
        if approved {
            rejectedKeys[key] = nil
            pairingAttempts.approved()
            // The wait between prompts is for strangers: the next phone may ask at once.
            lastPairingPrompt = nil
            // The phone may be between two attempts; it need not wait for the next one.
            if let device = Store.shared.pairedDevices.first(where: { $0.key == key }) { knock(device.id) }
        } else {
            pairingAttempts.rejected(at: Date())
            let count = (rejectedKeys[key]?.count ?? 0) + 1
            let minutes = min(60, 1 << (count - 1))
            rejectedKeys[key] = (count, Date().addingTimeInterval(TimeInterval(minutes * 60)))
            Journal.note("pairing rejected, muting that key for \(minutes) min")
        }
        await MainActor.run { AppState.shared.pairing = nil }
    }

    private var registered = false

    private func announced(by source: NWListener?) async {
        guard let source, source === listener else { return }
        registered = true
        await MainActor.run { if AppState.shared.unseen { AppState.shared.unseen = false } }
    }

    /// Without the permission the listener says so, or it is ready and never announced.
    private func checkAnnounced(_ source: NWListener) {
        Task {
            try? await Task.sleep(for: .seconds(8))
            guard source === listener, !registered, !stopping, NetworkInfo.localIPv4() != nil else { return }
            Journal.note("this Mac was not announced on the network")
            await MainActor.run { AppState.shared.unseen = true }
        }
    }

    /// What to show for a listener's error, in the user's words where macOS refused.
    private static func reason(_ error: NWError) async -> String {
        // kDNSServiceErr_PolicyDenied
        guard case .dns(-65570) = error else { return error.localizedDescription }
        await MainActor.run { AppState.shared.unseen = true }
        return String(localized: "Allow AndroMac under Local Network in System Settings.")
    }

    private func onListenerState(_ state: NWListener.State, of source: NWListener?) async {
        guard let source, source === listener else { return }
        switch state {
        case .ready:
            restartDelay = .seconds(3)
            if let port = source.port { preferredPort = port }
            await MainActor.run { AppState.shared.listener(.listening) }
            if !registered { checkAnnounced(source) }
            await refreshAddresses()
            // A phone that was told to stay away hears that this Mac started again.
            let back = Store.shared.takePausedBefore()
            if await SharedSettings.shared[.autoConnect] { back.forEach { knockPhones(only: $0, connect: true) } }
            knockPhones()
            await applyRemoteAccess()
        case .failed(let e):
            // Most likely the saved port is taken now: the next listener takes any free one.
            if onPreferredPort { preferredPort = nil }
            await restartListener(reason: Self.reason(e))
        case .waiting(let e):
            // With no network NWListener parks itself and returns to .ready ON ITS OWN once the
            // path comes back; rebuilding would be pointless churn. We only surface the state.
            let reason = await Self.reason(e)
            await MainActor.run { AppState.shared.listener(.failed(reason)) }
        case .cancelled:
            // Sleep, a network change or an OS cancellation also land here; we stay quiet only if
            // the user stopped us, otherwise the listener never returns and the app goes deaf.
            guard !stopping else { break }
            await restartListener(reason: "listener was cancelled")
        default:
            break
        }
    }

    /// `moved` when the Mac left a network or joined one.
    func refreshAddresses(moved: Bool = false) async {
        if moved, !stopping { lookAfterMove() }
        guard !stopping, let port = listener?.port,
              let announcement = MacAddresses(port: Int(port.rawValue), addresses: NetworkInfo.reachableAddresses()),
              announcement != addressAnnouncement else { return }
        addressAnnouncement = announcement
        await MainActor.run { AppState.shared.macEndpoints = announcement.endpoints }
        for deviceID in Array(sessions.keys) { await announceAddresses(to: deviceID) }
        // A new DHCP lease leaves the phones dialling the old address; a knock sends them to Bonjour.
        knockPhones()
    }

    private var moving: Task<Void, Never>?

    /// macOS likes to join a better network just as the display goes off. The address there can be the same, so
    /// nothing says that the links are dead: the phones waited for minutes. Each is asked, and called if it is silent.
    private func lookAfterMove() {
        moving?.cancel()
        moving = Task {
            // One move is several events.
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            Journal.note("the network changed, asking the phones")
            for id in Array(sessions.keys) { await probe(id, within: .seconds(5)) }
            knockPhones()
        }
    }

    var port: NWEndpoint.Port? { listener?.port }

    func applyRemoteAccess() async {
        guard #available(macOS 14.5, *) else { return }
        await RemoteAccess.shared.apply()
        await announceRemote()
    }

    /// PROTOCOL §7: where the phone finds this Mac from another network. Without an `id` it is off.
    func announceRemote() async {
        for deviceID in Array(sessions.keys) { await announceRemote(to: deviceID) }
    }

    private func announceRemote(to deviceID: String) async {
        guard #available(macOS 14.5, *) else { return }
        var message: [String: String] = ["t": "remote"]
        if let address = await RemoteAccess.shared.address {
            message["id"] = address.id.map { String(format: "%02x", $0) }.joined()
            message["relay"] = address.relay
        }
        guard let json = try? JSONEncoder().encode(message) else { return }
        _ = await send(json: json, to: deviceID)
    }

    /// PROTOCOL §5 `settings`: the switches the phone has too. Only between one phone and one Mac.
    func announceSettings() async {
        guard Store.shared.sharesSettings else { return }
        var message: [String: Any] = ["t": "settings"]
        for (setting, state) in Store.shared.sharedSettings { message[setting.rawValue] = state.json }
        _ = await send(message)
    }

    private func announceAddresses(to deviceID: String) async {
        guard let addressAnnouncement, let json = try? JSONEncoder().encode(addressAnnouncement) else { return }
        _ = await send(json: json, to: deviceID)
    }

    private func restartListener(reason: String) async {
        // The reason is for the log; the user sees only that the connection is coming back.
        Journal.note("restarting the listener (\(reason))")
        await MainActor.run { AppState.shared.listener(.failed(String(localized: "Restarting the connection…"))) }
        listener?.stateUpdateHandler = nil
        listener?.cancel()
        listener = nil
        let delay = restartDelay
        // On a permanent error (e.g. no local network permission) retrying every 3 s is a pointless wake-up.
        restartDelay = min(delay * 2, .seconds(30))
        try? await Task.sleep(for: delay)
        guard !stopping else { return }      // the user may have stopped us while we waited
        await start()
    }

    /// After waking from sleep the TCP session may already be dead, but the socket does not know
    /// it until the first write. A single `ping` write triggers the RST, the read loop drops and
    /// the connection is re-established.
    private func installWakeObserver() {
        guard wakeObserver == nil else { return }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in
            Journal.note("the Mac woke up")
            Task {
                await MeetingQuiet.shared.refresh()
                await Server.shared.pingAfterWake()
            }
        }
        // Going to sleep: tell every phone, so it parks instead of spending the night on its
        // redial ladder against a Mac that cannot answer (PROTOCOL §5 `sleep`, ENERGY rule 21).
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { _ in
            Journal.note("the Mac goes to sleep")
            Task {
                await Server.shared.giveBackRingers(MeetingQuiet.shared.handBack())
                await Server.shared.send(["t": "sleep"])
            }
        }
    }

    /// Before the link goes with the Mac: phones [MeetingQuiet] silenced get their ringer back, and
    /// Do Not Disturb that was on for this Mac's ends.
    func giveBackRingers(_ ringers: [String: String], disturb: [String] = []) async {
        for id in disturb { await send(["t": "system_control", "cmd": "dnd", "on": false], to: id) }
        for (id, mode) in ringers { await send(["t": "system_control", "cmd": "ringer", "mode": mode], to: id) }
    }

    private func pingAfterWake() async {
        // A successful TCP write only means bytes entered a local buffer. Require the pong,
        // otherwise a half-open link can keep the UI green indefinitely after wake or Wi-Fi loss.
        for id in Array(sessions.keys) { await probe(id) }
        // A listener that survived the sleep never turns .ready again, so the phones that were
        // told `sleep` hear it here.
        knockPhones()
        await applyRemoteAccess()
    }

    /// PROTOCOL §1 knock: one UDP datagram to each paired, unpaused phone that is not connected,
    /// at its last address. The phone restarts its redial ladder, so a Mac opened later is found
    /// in seconds instead of at the phone's next 300 s rung. The connection waits for a usable
    /// path on its own (Wi-Fi still joining after wake) and gives up after 30 s.
    /// A file was queued for a phone that is away: ask it to dial in now (paused phones stay away).
    func knock(_ deviceID: String) { knockPhones(only: deviceID) }

    /// `connect`: someone clicked Connect, which also ends a Disconnect made on the phone.
    private func knockPhones(only deviceID: String? = nil, connect: Bool = false) {
        let secret = connect ? Store.shared.secret : nil, now = UInt64(Date().timeIntervalSince1970 * 1000)
        for device in Store.shared.pairedDevices
        where sessions[device.id] == nil && !device.paused && (deviceID == nil || device.id == deviceID) {
            guard let address = device.lastAddress else { continue }
            let call = secret.map { Crypto.connectCall(Crypto.pairSecret($0, phone: device.key), time: now) }
            let payloads = [call, Data("andromac-knock".utf8)].compactMap { $0 }
            let conn = NWConnection(host: .init(address), port: 47391, using: .udp)
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    for (i, payload) in payloads.enumerated() {
                        conn.send(content: payload, completion: .contentProcessed { _ in
                            if i == payloads.count - 1 { conn.cancel() }
                        })
                    }
                case .failed: conn.cancel()
                default: break
                }
            }
            conn.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 30) { conn.cancel() }
        }
    }

    /// `within` a time of its own takes the place of a question still open.
    private func probe(_ deviceID: String, within: Duration? = nil) async {
        guard let session = sessions[deviceID], within != nil || probes[deviceID] == nil else { return }
        let token = UUID()
        probes[deviceID] = token
        probeTasks[deviceID]?.cancel()
        probeTasks[deviceID] = Task {
            do { try await Task.sleep(for: within ?? .seconds(20)) } catch { return }
            guard self.probes[deviceID] == token, self.sessions[deviceID] === session else { return }
            await self.closeSession(deviceID)
            // The phone may still hold its end of it.
            self.knockPhones(only: deviceID)
        }
        _ = await send(["t": "ping"], to: deviceID)
        await reportBattery(to: deviceID, withPing: true)
    }

    // MARK: connection

    /// The live session is preserved UNTIL the handshake completes. Previously the current session
    /// was closed as soon as a new connection arrived: anyone on the network could drop the phone
    /// with a single TCP connection. Now only an authenticated peer can take over.
    private func accept(_ conn: NWConnection) async {
        guard case .hostPort(let host, _) = conn.endpoint, MacAddresses.isPrivate(host) else {
            // PROTOCOL §3 — accept private and overlay source ranges before the pinned handshake.
            Journal.note("rejected a connection from outside the local network")   // the address is not logged
            conn.cancel()
            return
        }
        guard pendingHandshakes < maxPendingHandshakes else {
            conn.cancel()
            return
        }
        pendingHandshakes += 1
        defer { pendingHandshakes -= 1 }

        do {
            let session = try await handshake(conn)
            let deviceID = PairedDevice.id(of: session.peerStaticPub)

            // The handshake checked the key against the list as it was when the connection came
            // in, up to 10 s ago. Trust is decided again now, against the list as it is: a phone
            // forgotten in the meantime has no record and is refused.
            guard var device = Store.shared.device(forKey: session.peerStaticPub) else {
                Journal.note("a forgotten phone tried to connect, declining")
                await session.close()
                return
            }
            // The phone is heard out first: its hello says whether someone tapped Connect there,
            // and which auto-connect switch is newer, this Mac's or the phone's (PROTOCOL §3). A
            // phone that ends up off is told so it stops dialling, instead of retrying a closed
            // door all night. This has to bite HERE rather than by closing the socket later: the
            // phone reconnects on its own ladder, so anything that merely drops the link just
            // turns into a retry loop.
            guard let hello = await Self.firstMessage(session, within: handshakeTimeout) else {
                await session.close()
                return
            }
            // The wait suspended: a Forget, or a Connect clicked here, counts from now on.
            guard let current = Store.shared.device(forKey: session.peerStaticPub) else {
                Journal.note("a forgotten phone tried to connect, declining")
                await session.close()
                return
            }
            device = current
            guard hello["t"] as? String == "hello" else {
                await session.close()
                return
            }
            // A phone that still has its old switch off is let in and told auto-connect is on.
            if Self.isOff(hello["auto_connect"]) {
                _ = try? await session.send(Self.autoConnectMessage(device))
            }
            let first: [String: Any]? = hello
            // Let in although its switch is off here: only for as long as nobody changes it again.
            let overridden = device.paused
            let decidedAt = device.autoConnectChanged

            // Same phone reconnecting: replace its own row and leave every other phone alone.
            // The old read loop is cancelled first so it cannot tear down its successor.
            if sessions[deviceID] != nil {
                serveTasks[deviceID]?.cancel()
                await closeSession(deviceID, updateUI: false)
            }
            // Waiting for the hello and closing the old session both suspended: a Disconnect or
            // Forget may have landed meanwhile. Nothing suspends between this check and the install.
            guard Self.admits(session, overridden: overridden, decidedAt: decidedAt) else {
                await session.close()
                return
            }

            sessions[deviceID] = session
            // From another network it arrives through `RemoteAccess`, on this Mac's own address: that says
            // nothing about where the phone is, and adb must not be pointed at it.
            let remote = MacAddresses.isLoopback(host)
            let address = remote ? nil : Self.ipv4(host)
            Store.shared.updateDevice(id: deviceID) {
                $0.lastSeen = Date()
                $0.paused = false            // it dialled in, so its Disconnect is over
                if session.knowsSecret { $0.proven = true }
                if !remote { $0.lastAddress = address ?? String(describing: host) }
            }
            serveTasks[deviceID] = Task { await self.serve(session, id: deviceID, address: address, remote: remote, first: first) }
            Task { @MainActor in BluetoothCalls.shared.phoneArrived() }
        } catch let WireError.untrusted(key, name, sas, isFirstDevice, showing, at) {
            // An untrusted peer does not touch the current session; the user is simply asked.
            Journal.note("pairing required")      // the code itself stays out of the log
            await promptPairing(key: key, name: name, sas: sas, isFirstDevice: isFirstDevice,
                                address: Self.ipv4(host), showing: showing, at: at)
        } catch {
            Journal.note("handshake failed — \(Journal.why(error))")
        }
    }

    /// Paired right now, by the full key, and not paused, or let in despite it with the switch as it
    /// was then: one turned off since (a newer change) keeps the phone out after all.
    private static func admits(_ session: Session, overridden: Bool, decidedAt: Date?) -> Bool {
        guard let device = Store.shared.device(forKey: session.peerStaticPub) else { return false }
        return !device.paused || overridden && device.autoConnectChanged == decidedAt
    }

    /// The phone's first message, or nil if it does not come within the handshake budget.
    private static func firstMessage(_ session: Session, within timeout: Duration) async -> [String: Any]? {
        let timer = Task { try await Task.sleep(for: timeout); await session.close() }
        defer { timer.cancel() }
        return try? await session.receive()
    }

    /// Dated now: a phone from before 1.13 adopts it only when it is newer than its own switch.
    private static func autoConnectMessage(_ device: PairedDevice) -> [String: Any] {
        ["t": "auto_connect", "on": !device.paused, "ts": Int64((Date().timeIntervalSince1970 * 1000).rounded())]
    }

    /// Auto-connect is always on since 1.13: a phone kept away was the usual reason copies stopped
    /// arriving. An older phone still reporting off is told otherwise, never followed.
    private func syncAutoConnect(_ value: Any?, from deviceID: String) async {
        guard Self.isOff(value), let device = Store.shared.device(id: deviceID) else { return }
        _ = await send(Self.autoConnectMessage(device), to: deviceID)
    }

    private static func isOff(_ value: Any?) -> Bool { (value as? [String: Any])?["on"] as? Bool == false }

    /// Connect was clicked: an end to Disconnect's rest, here and on the phone.
    func connect(_ deviceID: String) async {
        Store.shared.updateDevice(id: deviceID) { $0.paused = false; $0.autoConnectChanged = Date() }
        guard let device = Store.shared.device(id: deviceID) else { return }
        _ = await send(Self.autoConnectMessage(device), to: deviceID)
        // A phone parked with its own switch off hears of this one by dialling in once (PROTOCOL §1).
        knockPhones(only: deviceID, connect: true)
    }

    /// Disconnect: the phone is told to stay away, then the link is hung up. A link
    /// too clogged to take that within a second is closed anyway: the panel must not keep showing
    /// it connected for as long as a stalled write takes to fail.
    func hangUp(_ deviceID: String, forgotten: Bool = false) async {
        await MainActor.run { ScreenMirror.shared.stopAll(of: deviceID) }
        Store.shared.updateDevice(id: deviceID) { $0.paused = true }
        let fallback = Task { try await Task.sleep(for: .seconds(1)); await self.disconnect(deviceID) }
        await giveBackRingers(MeetingQuiet.shared.handBack(deviceID))
        if forgotten { _ = await send(["t": "unpaired"], to: deviceID) }
        _ = await send(["t": "disconnect"], to: deviceID)
        fallback.cancel()
        await disconnect(deviceID)
    }

    /// The peer's IPv4 address as text, unwrapping ::ffff:a.b.c.d. adb uses IPv4 here.
    private static func ipv4(_ host: NWEndpoint.Host) -> String? {
        MacAddresses.ipv4Bytes(host)?.map(String.init).joined(separator: ".")
    }

    /// Races the handshake against a timeout. Without it a half-finished handshake (a peer that
    /// connects and then goes silent) would hold a slot forever.
    private func handshake(_ conn: NWConnection) async throws -> Session {
        let store = Store.shared
        let queue = self.queue
        let staticKey = store.identity()
        guard let secret = store.secret else { throw WireError.closed }     // the Keychain does not answer
        // Every trusted phone, not just the first. A paused device is deliberately still in the
        // list: pausing is "do not talk to me", not "forget me", so the handshake still succeeds
        // and `accept` is the one that declines — otherwise a paused phone would be shown to the
        // user as an unknown device asking to pair.
        let pins = store.pairedDevices.map { Session.Pin(key: $0.key, proven: $0.proven) }
        let asking = await MainActor.run { [PairingWindow.key, AppState.shared.pairing?.peerKey].compactMap { $0 } }
        let timeout = handshakeTimeout

        return try await withThrowingTaskGroup(of: Session?.self) { group in
            group.addTask {
                try await Session.accept(
                    connection: conn, queue: queue, staticKey: staticKey, secret: secret,
                    // An unknown phone has no name yet: it only says one inside the session, after
                    // pairing. Labelling the prompt with a paired phone's name would vouch for it.
                    peerName: "", pins: pins, asking: asking
                )
            }
            group.addTask {
                try await Task.sleep(for: timeout)
                // Closing the socket is the only way out: the handshake read does not observe
                // cancellation, it observes an error.
                conn.cancel()
                return nil
            }

            var timedOut = false
            while let result = try await group.next() {
                guard let session = result else { timedOut = true; continue }
                if timedOut { await session.close(); break }
                group.cancelAll()
                return session
            }
            throw WireError.protocolError("handshake timed out")
        }
    }

    private func promptPairing(key: Data, name: String, sas: String, isFirstDevice: Bool, address: String?,
                               showing: WireError.Showing, at: Date) async {
        // Past the limit the peer's word counts for nothing: a code on screen stays, and an attempt it
        // would rather drop is asked about like any other.
        let showing = pairingAttempts.believes(showing, at: at)
        // The code is per attempt (handshake v2). A phone that starts over shows a new one, and the
        // window follows it. Once the user confirmed on the phone, it pins and reconnects on its
        // backoff ladder without showing a code: the one on screen here is still the one to compare.
        if await MainActor.run(body: {
            if showing == .code { PairingWindow.show(code: sas, of: key) }
            return AppState.shared.pairing?.peerKey == key || PairingWindow.key == key
        }) { return }
        // It has this Mac paired and shows no code to compare. It has just been told (PROTOCOL §3).
        if showing == .nothing || showing == .paired { return }
        if let muted = rejectedKeys[key], Date() < muted.until { return }
        guard pairingAttempts.mayAsk(at: Date()) else { return }
        // The prompt shows the fingerprint so the user can recognise the device later. A new key
        // that shows the same 8 digits as a paired phone would borrow that phone's face, and
        // nothing legitimate produces one by chance (one in four billion), so it is never shown.
        let shown = PairedDevice.fingerprint(of: key)
        if Store.shared.pairedDevices.contains(where: { $0.key != key && PairedDevice.fingerprint(of: $0.key) == shown }) {
            Journal.note("refused a pairing key whose fingerprint matches a paired phone")
            return
        }
        // Counted from when the peer had the code: waiting past the limit with a good one gains nothing.
        if let last = lastPairingPrompt, at.timeIntervalSince(last) < 30 { return }
        lastPairingPrompt = Date()
        await MainActor.run {
            AppState.shared.pairing = .init(
                peerKey: key, peerName: name, sas: sas, isFirstDevice: isFirstDevice, address: address
            )
        }
    }

    private func serve(_ session: Session, id deviceID: String, address: String?, remote: Bool, first: sending [String: Any]?) async {
        let store = Store.shared
        let name = store.device(id: deviceID)?.name ?? ""
        await MainActor.run {
            AppState.shared.connected(deviceID, name: name, host: address, remote: remote)
            LinkStats.shared.sessionStarted(deviceID)
            NotificationHistory.shared.connected(deviceID)
        }

        var hello: [String: Any] = [
            "t": "hello", "name": store.deviceName, "platform": "macos",
            "proto": 3, "handshake": Int(Crypto.Suite.best.rawValue), "app": UpdateCheck.current.description,
            "shape": MacShape.current.rawValue,
            "caps": ["battery", "clipboard", "notification", "find_phone", "media", "file", "mac_control"],
        ]
        // Only where ML-KEM covers it: somebody recording a session without it could read the secret one day.
        if session.suite == .hybrid, !session.knowsSecret, let secret = store.secret {
            hello["secret"] = Crypto.pairSecret(secret, phone: session.peerStaticPub).base64EncodedString()
        }
        _ = await send(hello, to: deviceID)
        guard sessions[deviceID] === session else { return }
        await startReportingBattery(to: deviceID)
        await announceAddresses(to: deviceID)
        await announceRemote(to: deviceID)
        await announceSettings()
        // A send that failed closed the session; going on would bring back a phone that has left.
        guard sessions[deviceID] === session else { return }
        var images = SessionImages()
        // The hello a paused phone was let in on was read before this loop existed.
        if let first { await handle(first, bytes: 0, from: deviceID, session: session, images: &images) }
        guard sessions[deviceID] === session else { return }

        // One timer per phone. PROTOCOL §6.1 still holds: the phone never sets a timer of its own,
        // it only answers, so N phones cost N pings from the Mac and nothing on the battery side.
        pingTasks[deviceID] = Task { [pingInterval] in
            while !Task.isCancelled {
                // The tolerance lets macOS fold this wake-up into another; 240 s ± 15 is still far
                // inside the phone's 300 s read timeout.
                try? await Task.sleep(for: pingInterval, tolerance: .seconds(15))
                if Task.isCancelled { return }
                await self.probe(deviceID)
            }
        }

        // The pasteboard poller is shared: one watcher feeds every phone that wants the clipboard,
        // so a second device does not mean a second poll.
        await ClipboardWatcher.shared.startWatching(for: deviceID)

        while !Task.isCancelled {
            do {
                let (msg, bytes) = try await session.receiveCounted()
                guard sessions[deviceID] === session else { break }
                await handle(msg, bytes: bytes, from: deviceID, session: session, images: &images)
            } catch {
                Journal.note("session ended — \(Journal.why(error))")
                break
            }
        }
        // A handed-over session must not close its successor: when `accept` installs a new session
        // for the same phone this loop also ends here, and the row now belongs to someone else.
        if sessions[deviceID] === session { await closeSession(deviceID) }
    }

    /// Drop one phone's session, leaving every other phone connected.
    private func closeSession(_ deviceID: String, updateUI: Bool = true) async {
        // Out of the tables before the first `await`: the actor is reentrant, and a new session
        // for the same phone installed during the close must not be the one removed here.
        pingTasks[deviceID]?.cancel(); pingTasks[deviceID] = nil
        probeTasks[deviceID]?.cancel(); probeTasks[deviceID] = nil
        let unanswered = probes.removeValue(forKey: deviceID) != nil
        let session = sessions.removeValue(forKey: deviceID)
        batteryPeers.removeValue(forKey: deviceID)
        if batteryPeers.isEmpty { stopWatchingBattery() }
        serveTasks[deviceID] = nil
        // "Last seen" is when it left, not when it came: a phone connected all day was seen just now.
        // Only for a session that existed, so pausing an offline phone does not stamp it.
        if session != nil { Store.shared.updateDevice(id: deviceID) { $0.lastSeen = Date() } }
        cycles[deviceID] = nil
        // Before the first `await` that lets the phone's next session in: what is cleared below would
        // otherwise be what that session has just sent, and its notifications lost their buttons.
        // The phone may be back already; its row is the new session's then.
        let updateUI = updateUI && sessions[deviceID] == nil

        // The transfer and the counters always hear of it: a reconnect replaces the socket, and a
        // transfer left bound to the old one would hold the queue forever. Only the rows and the
        // status line are left alone on a reconnect, so the panel does not flicker.
        let stillConnected = !sessions.isEmpty
        await MainActor.run {
            FileTransfer.shared.sessionEnded(deviceID)
            IconCache.shared.forgetRequests(from: deviceID)
            NotificationHistory.shared.disconnected(deviceID)
            MacControl.shared.sessionEnded(deviceID)
            LiveActivities.shared.sessionEnded(deviceID)      // the phone sends them again when it is back
            ScreenMirror.shared.linkLost(deviceID)
            DoNotDisturb.shared.sessionEnded(deviceID)
            guard updateUI else { return }
            AppState.shared.removeDevice(id: deviceID)
            LiveActivities.shared.phoneLeft(deviceID)
            if !stillConnected { AppState.shared.status = .listening }
        }
        await session?.close()
        // The poller exists to feed phones; with none left it is just a timer burning cycles.
        // A Disconnect, on either side, has paused the phone; anything else is a drop.
        if sessions.isEmpty {
            await ClipboardWatcher.shared.stopWatching(dropped: Store.shared.device(id: deviceID)?.paused == false ? deviceID : nil,
                                                      unanswered: unanswered)
        }
    }

    private func startReportingBattery(to deviceID: String) async {
        batteryPeers.updateValue(nil, forKey: deviceID)
        if powerSource == nil,
           let source = IOPSNotificationCreateRunLoopSource({ _ in
               Task { await Server.shared.macPowerChanged() }
           }, nil)?.takeRetainedValue() {
            powerSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
        await reportBattery(to: deviceID)
    }

    private func stopWatchingBattery() {
        if let powerSource { CFRunLoopSourceInvalidate(powerSource) }
        powerSource = nil
    }

    private func macPowerChanged() async {
        for deviceID in Array(batteryPeers.keys) { await reportBattery(to: deviceID) }
    }

    /// A new percent by itself waits for the next ping: each one sent alone woke a sleeping phone's radio.
    private func reportBattery(to deviceID: String, withPing: Bool = false) async {
        // Read after each suspension so a newer event cannot be followed by an older sample.
        guard let last = batteryPeers[deviceID], let battery = MacPowerSource.battery(),
              battery.isNews(after: last, withPing: withPing), let json = try? JSONEncoder().encode(battery) else { return }
        batteryPeers[deviceID] = battery
        _ = await send(json: json, to: deviceID)
    }

    // MARK: incoming messages

    @concurrent
    private nonisolated static func parseApps(_ raw: sending [[String: Any]]) async -> [AppModes.App] {
        AppModes.parse(raw)
    }

    private struct SessionImages {
        var media = MediaIcons()
        var notification = ImageSlot(limit: 2 * NotificationImage.maxBytes)
    }

    private func handle(_ msg: sending [String: Any], bytes: Int, from deviceID: String,
                        session: Session, images: inout SessionImages) async {
        let type = msg["t"] as? String ?? ""
        // Any message proves the link: on a slow one, file chunks queued ahead of the pong took
        // longer than the probe waits, and a healthy transfer was cut.
        probeTasks[deviceID]?.cancel(); probeTasks[deviceID] = nil
        probes[deviceID] = nil
        if type != "notification" { images.notification.clear() }
        // Privacy: only the message type and size are counted, the content is never logged or stored.
        await MainActor.run { LinkStats.shared.recordReceived(type, bytes: bytes) }
        // Disconnect was clicked meanwhile: what follows would bring the phone's row back.
        guard sessions[deviceID] === session else { return }
        switch type {
        case "ping":
            await send(["t": "pong"], to: deviceID)

        case "pong": break

        case "remote":
            // 32 bytes as hex, or none: the phone's key for coming in from another network (PROTOCOL §7).
            let id = (msg["id"] as? String).flatMap(PairedDevice.remoteID(hex:))
            if Store.shared.device(id: deviceID)?.remoteID != id {
                Store.shared.updateDevice(id: deviceID) { $0.remoteID = id }
            }

        case "hello":
            let name = clip(msg["name"], 64).isEmpty ? "Android" : clip(msg["name"], 64)
            // We show no button in the UI for a capability the peer did not advertise.
            let caps = Set(msg["caps"] as? [String] ?? [])
            let fromPlay = msg["store"] as? String == "play"
            let appVersion = (msg["app"] as? String).flatMap { AppVersion.find(in: String($0.prefix(40))) }
            // Per device: with two phones, the second one's hello must not rename the first, and
            // its caps must land on its own row, which is what the device card and `refocus` read.
            let about = PairedDevice.About(hello: msg)
            if let known = Store.shared.device(id: deviceID), known.name != name || known.about != about {
                Store.shared.updateDevice(id: deviceID) { $0.name = name; $0.about = about }
            }
            await MainActor.run {
                // Back before the Mac noticed it was away: what the open page asked for went into the dead socket.
                PhoneCalls.shared.changed(from: deviceID)
                Messages.shared.reconnected(from: deviceID)
                ScreenMirror.shared.reconnected(deviceID)
                AppState.shared.update(deviceID: deviceID, name: name) {
                    $0.name = name
                    $0.caps = caps
                    $0.appVersion = appVersion
                    $0.fromPlay = fromPlay
                }
                let outside = AppState.shared.devices.first { $0.id == deviceID }?.remote == true
                Journal.note("a phone connected\(outside ? " from outside" : ""), AndroMac \(appVersion?.description ?? "unknown")\(fromPlay ? " from Google Play" : "")")
                FileTransfer.shared.peerReady()
                if caps.contains("apps") { PhoneApps.shared.refreshIfUnknown(deviceID) }
            }
            await syncAutoConnect(msg["auto_connect"], from: deviceID)

        // Disconnect tapped on the phone: it stays away until Connect there or here, or a restart.
        case "disconnect":
            Journal.note("Disconnect was tapped on the phone")
            Store.shared.updateDevice(id: deviceID) { $0.paused = true }
            // Its screen comes over adb, not over this session, and the phone no longer says that it is open.
            await MainActor.run { ScreenMirror.shared.stopAll(of: deviceID) }
            await session.close()

        case "mac_control":
            guard let command = MacCommand(msg) else { break }
            await MainActor.run { MacControl.shared.handle(command, from: deviceID) }

        case "mirror":
            await MainActor.run { ScreenMirror.shared.stopAll(of: deviceID) }

        case "auto_connect":
            await syncAutoConnect(msg, from: deviceID)

        // The phone found this Mac older than itself, and its user asked to update here.
        case "update_now":
#if !APPSTORE
            Task { @MainActor in await UpdateCheck.shared.checkNow(manual: true) }
#else
            Task { @MainActor in UpdateCheck.openAppStore() }
#endif

        case "settings":
            let theirs = SharedSetting.allCases.reduce(into: [SharedSetting: SettingState]()) { $0[$1] = SettingState(msg[$1.rawValue]) }
            await MainActor.run { SharedSettings.shared.merge(theirs) }

        case "update_channel":
            // As with `settings`: one of several phones does not decide for this Mac.
#if !APPSTORE
            guard Store.shared.sharesSettings, let beta = msg["nightly"] as? Bool else { break }
            await MainActor.run { UpdateCheck.shared.follow(beta: beta) }
#else
            break
#endif

        case "battery":
            guard Store.shared.syncBattery, let level = msg["level"] as? Int else { break }
            let b = AppState.Battery(
                level: level,
                charging: msg["charging"] as? Bool ?? false,
                status: msg["status"] as? String ?? "unknown",
                temperature: msg["temp"] as? Double,
                minutesLeft: (msg["minutes_left"] as? Int).flatMap(MacBattery.estimate),
                cycles: (msg["cycles"] as? Int).flatMap { (1...100_000).contains($0) ? $0 : nil }
            )
            let paired = Store.shared.device(id: deviceID)
            let name = paired?.name ?? ""
            let kept = KeptBattery(level: b.level, charging: b.charging, minutesLeft: b.minutesLeft)
            if let paired, paired.lastBattery?.level != kept.level || paired.lastBattery?.charging != kept.charging || paired.lastBattery?.minutesLeft != kept.minutesLeft {
                Store.shared.updateDevice(id: deviceID) { $0.lastBattery = kept }
            }
            await MainActor.run {
                AppState.shared.update(deviceID: deviceID, name: name) { $0.battery = b }
                BluetoothCalls.shared.phoneArrived(reporting: true)
            }
            if cycles[deviceID, default: ChargeCycle()].reachedFull(level: level, charging: b.charging, status: b.status),
               UserDefaults.standard.bool(forKey: "fullAlert") {
                await NotificationMirror.shared.showFullBattery(phone: name, peer: deviceID)
            }
            await checkLowBattery(b, from: deviceID)

        case "bt_pair_result":
            let state = clip(msg["state"], 32), name = clip(msg["name"], 64)
            await MainActor.run { BluetoothCalls.shared.pairResult(state, name: name, from: deviceID) }

        case "clipboard":
            // Capped like the phone caps what it sends (PROTOCOL §5): the history keeps 50 of these.
            guard Store.shared.syncClipboard, let raw = msg["text"] as? String, !raw.isEmpty else { break }
            let text = ClipboardMessage.clipped(raw)
            let sensitive = msg["sensitive"] as? Bool == true
            await ClipboardWatcher.shared.applyFromPhone(text, sensitive: sensitive)
            // On the clipboard only: the panel would show a password in clear.
            guard !sensitive else { break }
            // Shared from the phone's share sheet, not merely copied: the user wants it here now.
            if msg["shared"] as? Bool == true, Store.shared.openSharedLinks, let link = WebLink.find(in: text) {
                await MainActor.run { _ = NSWorkspace.shared.open(link) }
            }
            let name = Store.shared.device(id: deviceID)?.name ?? ""
            await MainActor.run {
                AppState.shared.update(deviceID: deviceID, name: name) { $0.lastClipboard = text }
            }

        case "media":
            guard Store.shared.syncMedia else { break }
            // active=false → nothing is playing on the phone any more, the row is removed entirely.
            let mediaName = Store.shared.device(id: deviceID)?.name ?? ""
            guard msg["active"] as? Bool == true else {
                images.media = MediaIcons()
                await MainActor.run {
                    AppState.shared.update(deviceID: deviceID, name: mediaName) { $0.controls.media = nil }
                }
                break
            }
            let m = AppState.Media(
                playing: msg["playing"] as? Bool ?? false,
                title: clip(msg["title"]),
                artist: clip(msg["artist"]),
                app: clip(msg["app"]),
                pkg: clip(msg["pkg"]),
                progress: AppState.Media.Progress(msg),
                // Untrusted: two at most, each icon checked and re-encoded like a picture.
                actions: (msg["actions"] as? [[String: Any]] ?? []).prefix(2).enumerated().compactMap { index, a in
                    guard let id = a["id"] as? String, !id.isEmpty, id.count <= 200 else { return nil }
                    return AppState.Media.Action(
                        id: id, name: clip(a["name"]),
                        icon: images.media.icon(a["icon"], at: index))
                }
            )
            // Untrusted like a notification's picture: checked and re-encoded before it is shown.
            let art = NotificationImage.sanitize(base64: msg["art"], kind: "picture")?.data
            await MainActor.run {
                AppState.shared.update(deviceID: deviceID, name: mediaName) { device in
                    var media = m
                    media.art = art ?? (m.sameTrack(device.controls.media) ? device.controls.media?.art : nil)
                    device.controls.media = media
                }
            }

        case "system":
            // Ringer and volume, sent on connect and whenever they change on the phone (PROTOCOL §5).
            // The values are clamped here: the controls are drawn from them, and a bogus maximum
            // would put the slider somewhere impossible.
            let max = min(Swift.max(msg["volume_max"] as? Int ?? 0, 0), 100)
            let system = AppState.PhoneSystem(
                ringer: ["normal", "vibrate", "silent"].contains(clip(msg["ringer"], 16))
                    ? clip(msg["ringer"], 16) : "normal",
                volume: min(Swift.max(msg["volume"] as? Int ?? 0, 0), max),
                volumeMax: max,
                canSilence: msg["can_silence"] as? Bool ?? false,
                wirelessDebugging: msg["wireless_debugging"] as? Bool ?? false,
                streams: Self.streams(msg["streams"]),
                unlocked: (msg["unlocked"] as? Double).map { Date(timeIntervalSince1970: $0) },
                dnd: msg["dnd"] as? Bool,
                nextAlarm: (msg["next_alarm"] as? Double).map { Date(timeIntervalSince1970: $0) },
                wallpaper: msg["wallpaper"] as? Int,
                debuggingSwitch: msg["debugging_switch"] as? Bool
            )
            let systemName = Store.shared.device(id: deviceID)?.name ?? ""
            await MainActor.run {
                AppState.shared.heardRinger(from: deviceID)
                let before = AppState.shared.devices.first { $0.id == deviceID }?.controls.system?.wallpaper
                AppState.shared.update(deviceID: deviceID, name: systemName) { $0.controls.system = system }
                ScreenMirror.shared.phoneReported(deviceID: deviceID, wirelessDebugging: system.wirelessDebugging)
                if system.wallpaper != before { Task { await PhoneWallpaper.shared.refresh(deviceID) } }
                MeetingQuiet.shared.phoneReported(deviceID)
                DoNotDisturb.shared.phoneReported(deviceID)
            }

        case "notification":
            let mode = Store.shared.alerts(from: deviceID)
            guard Store.shared.syncNotifications, mode != "off" else { images.notification.clear(); break }
            let image: NotificationImage.Clean?
            if msg["redacted"] as? Bool == true {
                images.notification.clear()
                image = nil
            } else {
                image = images.notification.sanitize(msg["img"], kind: msg["img_kind"])
            }
            let id = msg["id"] as? String ?? "", coming = msg["redacted"] as? Bool == true ? nil : LiveActivity(msg)
            await NotificationMirror.shared.show(msg, image: image, from: deviceID, mode: mode)
            await LiveActivities.shared.expect(coming, id: id, from: deviceID)

        case "app_modes":
            let raw = msg["apps"] as? [[String: Any]] ?? []
            let apps = await Self.parseApps(raw)
            // A reconnect or Forget may have superseded the list during the localized sort.
            guard sessions[deviceID] === session else { return }
            await MainActor.run {
                guard Store.shared.device(id: deviceID) != nil else { return }
                AppModes.shared.replace(with: apps, from: deviceID)
            }

        case "launcher_apps":
            let apps = PhoneApp.list(msg["apps"] as? [[String: Any]] ?? [])
            await MainActor.run {
                guard Store.shared.device(id: deviceID) != nil else { return }
                PhoneApps.shared.replace(with: apps, from: deviceID)
            }

        case "app_icon":
            guard let pkg = msg["pkg"] as? String, pkg.count <= 256, let png = msg["png"] as? String else { break }
            await IconCache.shared.store(pkg: pkg, base64PNG: png, from: deviceID)
            await LiveActivities.shared.draw()

        case "notification_remove":
            guard let id = msg["id"] as? String else { break }
            await NotificationMirror.shared.remove(id, from: deviceID)
            await LiveActivities.shared.expect(nil, id: id, from: deviceID)

        case "live":
            guard let activity = LiveActivity(msg) else { break }
            await MainActor.run {
                guard Store.shared.device(id: deviceID) != nil else { return }
                LiveActivities.shared.arrived(activity, from: deviceID)
            }

        case "live_remove":
            guard let id = msg["id"] as? String else { break }
            await LiveActivities.shared.removed(id, from: deviceID)

        case "report":
            reports.removeValue(forKey: deviceID)?.resume(returning: (msg["text"] as? String).map { String($0.prefix(400_000)) })

        case "adb_proof":
            guard let proof = msg["proof"] as? String, let plain = msg["plain"] as? Bool else { break }
            await MainActor.run { ScreenMirror.shared.phoneProved(deviceID, proof: proof, plain: plain) }

        case "call_audio" where msg["mac"] as? String == "muted":
            await MainActor.run { CallVoice.shared.wasMuted(on: deviceID) }

        case "call_audio":
            let sound = CallSound(msg), mac = msg["mac"] as? String
            await MainActor.run {
                guard let paired = Store.shared.device(id: deviceID) else { return }
                AppState.shared.update(deviceID: deviceID, name: paired.name) { $0.callSound = sound }
                if mac == "phone" { CallVoice.shared.wentBack(on: deviceID) }
                // Bluetooth pressed in the phone's call screen. Before macOS 26 the sound comes over Bluetooth itself.
                if mac == "wanted", !BluetoothCalls.carriesSound, BluetoothCalls.shared.chosen(on: deviceID) {
                    Journal.note("calls: asked for on the phone")
                    CallVoice.shared.start(on: AppState.shared.devices.first { $0.id == deviceID && !$0.remote })
                }
            }

        // PROTOCOL §5 Messages. Parsed and clamped here, off the main thread; the window takes
        // them only from the phone it is showing, and only while it is open.
        case "sms_threads":
            guard let list = SMS.threads(msg) else { break }
            await MainActor.run { Messages.shared.threadsArrived(list, from: deviceID) }

        case "sms_messages":
            guard let list = SMS.messages(msg) else { break }
            await MainActor.run { Messages.shared.messagesArrived(list, from: deviceID) }

        case "sms_sent":
            guard let sent = SMS.sent(msg) else { break }
            await MainActor.run { Messages.shared.result(sent, from: deviceID) }

        case "sms_changed":
            await MainActor.run { Messages.shared.changed(from: deviceID) }

        // PROTOCOL §5 Calls: read here, off the main thread, and kept only by an open Calls page.
        case "call_log":
            guard let list = CallBook.log(msg) else { break }
            await MainActor.run { PhoneCalls.shared.logArrived(list, from: deviceID) }

        case "contacts":
            guard let list = CallBook.contacts(msg) else { break }
            await MainActor.run { PhoneCalls.shared.contactsArrived(list, from: deviceID) }

        case "calls_changed":
            await MainActor.run { PhoneCalls.shared.changed(from: deviceID) }

        case _ where type.hasPrefix("file_"):
            // PROTOCOL §5 file_* — offer/accept/chunk/ack/done/result/cancel, both directions.
            await FileTransfer.shared.handle(type, msg, from: deviceID)

        default:
            break        // unknown type: ignore silently (forward compatibility)
        }
    }

    /// Incoming text fields are untrusted: the type is validated and the value is clipped at 200
    /// characters. The panel shows a single line, so longer text is not worth keeping.
    /// The `streams` object of a `system` message: only the three known names, each `[level, max]`
    /// clamped as the media volume is.
    static func streams(_ value: Any?) -> [String: AppState.PhoneSystem.Level] {
        guard let raw = value as? [String: Any] else { return [:] }
        var out: [String: AppState.PhoneSystem.Level] = [:]
        for name in ["ring", "notification", "alarm"] {
            guard let pair = raw[name] as? [Int], pair.count == 2 else { continue }
            let max = min(Swift.max(pair[1], 0), 100)
            out[name] = .init(value: min(Swift.max(pair[0], 0), max), max: max)
        }
        return out
    }

    private func clip(_ value: Any?, _ limit: Int = 200) -> String {
        String((value as? String ?? "").prefix(limit))
    }

    /// If the phone is out of reach, its battery dies silently. One notification is enough: the
    /// flag resets when the phone is plugged in or rises 5 points above the threshold, otherwise
    /// it would repeat on every `battery` message.
    private func checkLowBattery(_ b: AppState.Battery, from deviceID: String) async {
        let threshold = Store.shared.lowBatteryThreshold
        if b.charging || b.level > threshold + 5 { lowBatteryAlerted.remove(deviceID) }
        guard Store.shared.lowBatteryAlert, !lowBatteryAlerted.contains(deviceID),
              !b.charging, b.level <= threshold else { return }
        lowBatteryAlerted.insert(deviceID)
        let name = Store.shared.device(id: deviceID)?.name ?? ""
        await NotificationMirror.shared.showLowBattery(level: b.level, phone: name, peer: deviceID)
    }

    /// The phone's half of a problem report, for the user to read and send (PROTOCOL §5 `report`). Nil if it does not answer.
    func phoneReport(_ deviceID: String) async -> String? {
        guard reports[deviceID] == nil else { return nil }
        return await withCheckedContinuation { answer in
            reports[deviceID] = answer
            Task {
                if await send(["t": "report"], to: deviceID) { try? await Task.sleep(for: .seconds(5)) }
                reports.removeValue(forKey: deviceID)?.resume(returning: nil)
            }
        }
    }
    private var reports: [String: CheckedContinuation<String?, Never>] = [:]

    // MARK: outgoing messages (from other components)

    /// Send to one phone. `false` = it did not go out: the phone is not connected or the write
    /// failed. The first write notices a dead socket, so the session is torn down right there.
    @discardableResult
    func send(_ msg: sending [String: Any], to deviceID: String) async -> Bool {
        guard let json = Self.encode(msg) else { return false }
        return await send(json: json, to: deviceID)
    }

    /// Encode on the server actor so a large chunk never needs a Base64 string on the main actor.
    @discardableResult
    func sendFileChunk(id: String, seq: Int, data: Data, to deviceID: String) async -> Bool {
        guard let json = try? FileTransferMath.chunkJSON(id: id, seq: seq, data: data) else { return false }
        return await send(json: json, to: deviceID)
    }

    /// `sms_request` and `sms_send` go only to a phone that advertised `sms` (PROTOCOL §5).
    @discardableResult
    func sendSMS(_ msg: sending [String: Any], to deviceID: String) async -> Bool {
        let capable = await MainActor.run {
            AppState.shared.devices.first { $0.id == deviceID }?.caps.contains("sms") == true
        }
        guard capable else { return false }
        return await send(msg, to: deviceID)
    }

    /// Send to every connected phone. What "sync" means for anything not addressed at one device in
    /// particular. Returns true if at least one phone took it.
    @discardableResult
    func send(_ msg: sending [String: Any]) async -> Bool {
        guard !sessions.isEmpty, let json = Self.encode(msg) else { return false }
        return await deliver(json, to: Array(sessions.keys))
    }

    /// Send only to the phones the user chose as clipboard targets.
    ///
    /// With two phones, "sync my clipboard" is a different answer for each, so the Mac's clipboard
    /// goes where it was asked to go and nowhere else.
    @discardableResult
    func sendToClipboardTargets(_ msg: ClipboardMessage) async -> Bool {
        let targets = Store.shared.pairedDevices
            .filter(\.receivesClipboard)
            .map(\.id)
            .filter { sessions[$0] != nil }
        guard !targets.isEmpty, let json = try? msg.json() else { return false }
        return await deliver(json, to: targets)
    }

    /// Whether the phones the clipboard goes to are still there.
    func askClipboardTargets() async {
        for phone in Store.shared.pairedDevices where phone.receivesClipboard { await probe(phone.id) }
    }

    /// Encode once, seal per session. `Session.send(json:)` exists for exactly this.
    private func deliver(_ json: Data, to ids: [String]) async -> Bool {
        var delivered = false
        for deviceID in ids where await send(json: json, to: deviceID) { delivered = true }
        return delivered
    }

    private func send(json: Data, to deviceID: String) async -> Bool {
        guard let session = sessions[deviceID] else { return false }
        let size: Int
        do {
            size = try await session.send(json: json)
        } catch {
            Journal.note("send failed — \(Journal.why(error))")
            // The first write notices a dead socket, so this phone's session ends right here —
            // and only this phone's.
            if sessions[deviceID] === session {
                serveTasks[deviceID]?.cancel()
                await closeSession(deviceID)
            }
            return false
        }
        // Not awaited: at quit the main thread waits for the goodbyes to go out, and only the first did.
        Task { @MainActor in LinkStats.shared.recordSent(bytes: size) }
        return true
    }

    private static func encode(_ msg: sending [String: Any]) -> Data? {
        try? JSONSerialization.data(withJSONObject: msg, options: [.withoutEscapingSlashes])
    }

    /// Hang up on one phone without forgetting it. Pairing survives.
    func disconnect(_ deviceID: String) async {
        serveTasks[deviceID]?.cancel()
        await closeSession(deviceID)
    }
}
