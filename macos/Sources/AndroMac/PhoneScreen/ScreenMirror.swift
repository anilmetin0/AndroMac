// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import CryptoKit
import Foundation
import LocalAuthentication

/// The phone's screen in a window on the Mac, with mouse and keyboard control, through scrcpy.
///
/// scrcpy does the hard part (the capture server it pushes to the phone, H.264 or H.265 decoding,
/// input injection, audio) and it does it over adb, Android's own debugging channel. That channel
/// is the reason this needs no extra permission in the AndroMac app on the phone and no consent
/// prompt per session, and it is also the one thing the user has to switch on: Wireless debugging
/// in Developer options, or a USB cable. Pairing with that switch is adb's own TLS pairing, a
/// 6-digit code shown on the phone, done once per Mac.
///
/// The same way opens one phone app in a window of its own, on a virtual display: the phone's
/// screen stays as it is (`start(app:)`).
///
/// This class only finds the right adb device for a connected phone and starts or stops scrcpy.
/// Release builds carry scrcpy and adb inside the bundle (`build.sh`, `scripts/fetch-scrcpy.sh`);
/// a build from source falls back to a Homebrew install.
@MainActor
final class ScreenMirror: ObservableObject {

    static let shared = ScreenMirror()

    enum Phase: Equatable {
        case idle
        case starting
        /// Neither Wireless debugging nor a cable reaches this phone.
        case needsDebugging
        /// Wireless debugging is on, but this Mac has not been paired with it yet.
        case needsPairing
        /// A cable is in, and the phone is showing "Allow USB debugging?".
        case needsApproval
        /// A build from source without scrcpy on the machine.
        case notInstalled
        /// The phone is on another network, where adb does not reach it.
        case away
        case failed(String)

        var busy: Bool { self == .starting }
    }

    @Published private(set) var phases: [String: Phase] = [:] {
        didSet {
            // A start from a menu has nothing on screen to say why it failed: the phone's page opens and does.
            for (id, phase) in phases where phase != oldValue[id] && phase != .idle && !phase.busy && requests[id]?.fromMenu == true {
                requests[id]?.fromMenu = false
                Task { AppState.shared.showPhone(id) }
            }
        }
    }

    /// The windows on screen, by `key`: the mirror of a phone's screen, and each app opened from it.
    @Published private(set) var open = Set<String>()

    var inUse: Bool { !processes.isEmpty || phases.values.contains(.starting) }

    func isMirroring(_ deviceID: String) -> Bool { open.contains(deviceID) }
    func isPlayingSound(of deviceID: String) -> Bool { open.contains(Self.key(deviceID, nil, sound: true)) }
    func isOpen(_ app: PhoneApp, on deviceID: String) -> Bool { open.contains(Self.key(deviceID, app)) }
    /// The app a start is under way for.
    func starting(on deviceID: String) -> PhoneApp? { phase(deviceID).busy ? requests[deviceID]?.app : nil }

    /// One scrcpy process per key. A package name has no space in it.
    private static func key(_ deviceID: String, _ app: PhoneApp?, sound: Bool = false) -> String {
        sound ? deviceID + " sound" : app.map { deviceID + " " + $0.pkg } ?? deviceID
    }

    @Published private(set) var capabilities = [String: Scrcpy.Capabilities]()
    @Published var quality = Scrcpy.Quality.load(.standard) {
        didSet {
            guard oldValue != quality, !DemoMode.isOn else { return }
            UserDefaults.standard.set(try? JSONEncoder().encode(quality), forKey: "mirrorQuality")
            pending?.cancel()
            guard !processes.isEmpty else { return }
            pending = Task {
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
                // An app window would lose what is open in it; it takes the new quality the next time.
                for (id, process) in processes where process.isRunning && restarts[id] == nil && sessions[id]?.app == nil && sessions[id]?.sound != true {
                    restarts[id] = Self.geometry(pid: process.processIdentifier)
                    process.terminate()
                }
            }
        }
    }
    private var pending: Task<Void, Never>?
    private struct Session {
        let deviceID: String
        let app: PhoneApp?
        /// The phone's sound alone, with no window.
        let sound: Bool
        /// What that sound is, as it was when the start was allowed: the microphone asks first.
        let source: String
        let serial: String
        let title: String
        let tools: Tools
        /// Which place on the display an app window takes, so that several stand side by side.
        var slot = 0
    }
    private var sessions = [String: Session]()
    private var restarts = [String: [String]]()

    private static func geometry(pid: pid_t) -> [String] {
        guard let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]],
              let window = windows.first(where: { $0[kCGWindowOwnerPID as String] as? Int32 == pid }),
              let bounds = window[kCGWindowBounds as String] as? [String: NSNumber],
              let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return [] }
        // CG reports the frame from the top left. SDL asks for the content area.
        let content = NSWindow.contentRect(forFrameRect: frame, styleMask: [.titled, .resizable, .closable, .miniaturizable])
        // scrcpy takes the place in points and the size in pixels. AppKit counts y from the bottom
        // of the first screen.
        let middle = NSPoint(x: frame.midX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - frame.midY)
        let scale = (NSScreen.screens.first { $0.frame.contains(middle) } ?? .main)?.backingScaleFactor ?? 1
        return ["--window-x=\(Int(content.minX))", "--window-y=\(Int(frame.minY + frame.height - content.height))",
                "--window-width=\(Int(content.width * scale))", "--window-height=\(Int(content.height * scale))"]
    }

    private var processes: [String: Process] = [:] {
        didSet {
            let keys = Set(processes.keys)
            if keys != open { open = keys }
        }
    }
    /// The last start request per phone, so a retry, a successful pairing, or the phone reporting
    /// that Wireless debugging came on can pick up where the user left off.
    private var requests: [String: (host: String?, title: String, app: PhoneApp?, sound: Bool, fromMenu: Bool)] = [:]
    /// The window each phone is starting, by `key`. The next start waits for it: two scrcpy starts at
    /// once on one phone replace each other's server file, and both end with an error.
    private var launching: [String: String] = [:]
    /// What to say once the window that is starting is open.
    private var notes: [String: String] = [:]
    /// What the Wi-Fi to a phone carried when its first window opened, in megabits a second.
    private var links: [String: Double] = [:]
    /// Phones whose slow Wi-Fi has been mentioned: once is enough.
    private var slowSaid: Set<String> = []
    /// The adb server this app started, if it started one. adb daemonizes and outlives both scrcpy
    /// and AndroMac, keeping its USB and mDNS watchers and its link to the phone; one this app
    /// started is stopped when the last mirror ends. A server someone else started is left alone.
    private var ownedServer: URL?
    /// Phones whose screen was off when their first window opened, and the session that keeps it off.
    private struct Dark {
        let process: Process
        /// Reads the phone's touchscreen and buttons, to notice somebody picking it up.
        let hands: Process
        let serial: String
        let adb: URL
        /// The phone's own screen was open too, so it may have been unlocked from here.
        var mirrored: Bool
        /// It was: whoever picks it up gets the lock screen.
        var unlocked = false
        /// The phone turns itself off, and so locks, should the connection break.
        let locksItself: Bool
        /// The PIN on its way.
        var typing: Shell?
    }

    /// A running shell that can be ended before, or while, it gets its input.
    final class Shell: @unchecked Sendable {
        private let lock = NSLock()
        private var process: Process?
        private var ended = false

        func write(_ input: String, to pipe: FileHandle, of process: Process) {
            lock.withLock {
                guard !ended else { return }
                self.process = process
                try? pipe.write(contentsOf: Data(input.utf8))
            }
        }

        func end() {
            lock.withLock {
                ended = true
                if let process, process.isRunning { process.terminate() }
            }
        }
    }
    private var dark = [String: Dark]()

    private init() {
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { ScreenMirror.shared.macUnlocked = Date() } }
        // scrcpy is a separate process and would outlive the app.
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                ScreenMirror.shared.stopAll()
                ScreenMirror.shared.releaseServer()
            }
        }
    }

    /// Start the adb server if none is running, and remember that it is ours.
    private func ensureServer(_ adb: URL) async {
        let (_, out) = await Self.run(adb, ["start-server"])
        if out.contains("daemon started successfully") { ownedServer = adb }
    }

    /// Stop the adb server this app started once nothing uses it.
    private func releaseServer() {
        guard let adb = ownedServer, processes.isEmpty, dark.isEmpty, !phases.values.contains(.starting) else { return }
        ownedServer = nil
        let process = Process()
        process.executableURL = adb
        process.arguments = ["kill-server"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    func phase(_ deviceID: String) -> Phase { phases[deviceID] ?? .idle }

    // MARK: entry points

    func toggle(deviceID: String, host: String?, title: String, fromMenu: Bool = false) {
        if processes[deviceID] != nil { stop(deviceID) } else { start(deviceID: deviceID, host: host, title: title, fromMenu: fromMenu) }
    }

    /// The phone's sound on this Mac's speakers, without its screen.
    func toggleSound(of deviceID: String, host: String?, title: String, fromMenu: Bool = false) {
        if let process = processes[Self.key(deviceID, nil, sound: true)] { process.terminate() }
        else { start(deviceID: deviceID, host: host, title: title, sound: true, fromMenu: fromMenu) }
    }

    /// The phone's whole screen, or with `app` that app in a window of its own. An app that is
    /// open already comes to the front instead.
    func start(deviceID: String, host: String?, title: String, app: PhoneApp? = nil, sound: Bool = false, fromMenu: Bool = false) {
        if app != nil, let process = processes[Self.key(deviceID, app)] {
            Task { await Self.bringForward(process.processIdentifier) }
            return
        }
        guard !phase(deviceID).busy, processes[Self.key(deviceID, app, sound: sound)] == nil else { return }
        requests[deviceID] = (host, title, app, sound, fromMenu)
        // Without its address `resolve` would take the one phone adb has, which cannot be this one.
        if AppState.shared.devices.first(where: { $0.id == deviceID })?.remote == true {
            phases[deviceID] = .away
            return
        }
        phases[deviceID] = .starting
        let source = quality.source
        Task {
            // The sound a phone plays shows nothing and controls nothing. Its microphone listens.
            let proof = LAContext()
            if !sound || source != "output", await !confirmed(for: deviceID, with: proof) {
                phases[deviceID] = nil
                return settle(deviceID)
            }
            await ScrcpyUpdate.shared.installation?.value
            guard let tools = Tools.find(downloaded: await ScrcpyUpdate.downloaded()) else {
                phases[deviceID] = .notInstalled
                return settle(deviceID)
            }
            await ensureServer(tools.adb)
            switch await Self.resolve(host: host, adb: tools.adb) {
            case .success(let serial):
                guard await isThisPhone(deviceID, serial: serial, adb: tools.adb) else {
                    phases[deviceID] = .failed(String(localized: "AndroMac could not make sure that this is your phone, so it did not open its screen. Try again, or connect the phone with a cable."))
                    return settle(deviceID)
                }
                // Asked for before anything on the phone changes.
                let secret = app == nil && !sound ? await pin(of: deviceID, serial: serial, tools: tools, proof: proof) : nil
                if !sound { await wake(deviceID, serial: serial, tools: tools, mirror: app == nil) }
                if let secret { await unlock(deviceID, with: secret) }
                // Beside a window that is open it would measure what that one leaves, and disturb it.
                if !sound, !sessions.values.contains(where: { $0.deviceID == deviceID }) {
                    links[deviceID] = AdbOutput.isWireless(serial) ? await Self.speed(adb: tools.adb, serial: serial) : nil
                }
                // A phone's encoders do not change; an app window need not wait for them again.
                if !sound, app == nil || capabilities[deviceID] == nil {
                    async let display = Self.run(tools.adb, ["-s", serial, "shell", "dumpsys", "display"])
                    let list = await Self.run(tools.scrcpy, ["--serial=\(serial)", "--list-encoders"],
                                              environment: tools.environment())
                    capabilities[deviceID] = await Scrcpy.Capabilities(display: display.out, encoders: list.out)
                }
                let taken = Set(sessions.values.filter { $0.app != nil }.map(\.slot))
                launch(Session(deviceID: deviceID, app: app, sound: sound, source: source, serial: serial,
                               title: app?.label ?? title, tools: tools, slot: (0...).first { !taken.contains($0) } ?? 0))
            case .failure(let problem):
                phases[deviceID] = problem.phase
                settle(deviceID)
            }
        }
    }

    /// A sleeping phone renders no frames until something wakes it, and the window stays black
    /// meanwhile. One whose screen is off keeps it off while its windows are open (`darkArguments`).
    /// Waking never unlocks a phone.
    private func wake(_ deviceID: String, serial: String, tools: Tools, mirror: Bool) async {
        if dark[deviceID] != nil {
            if mirror { dark[deviceID]?.mirrored = true }
            return
        }
        let (_, out) = await Self.run(tools.adb, ["-s", serial, "shell", "dumpsys power | grep -m1 mWakefulness="],
                                      timeout: .seconds(3))
        guard out.contains("Dozing") || out.contains("Asleep") else { return }
        let process = Process(), output = Pipe(), log = LastLine()
        process.executableURL = tools.scrcpy
        let locksItself = PhonePIN.isSaved(for: deviceID) == true
        process.arguments = ["--serial=\(serial)"] + Scrcpy.darkArguments
            + (locksItself ? ["--power-off-on-close"] : [])
        process.environment = tools.environment(hidden: true)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = output
        // The next scrcpy waits for this one: two starts at once replace each other's server file.
        let (started, signal) = AsyncStream.makeStream(of: Void.self)
        output.fileHandleForReading.readabilityHandler = { handle in
            if log.feed(handle.availableData) { signal.finish() }
        }
        process.terminationHandler = { process in
            output.fileHandleForReading.readabilityHandler = nil
            signal.finish()
            Task { @MainActor in
                guard let phone = ScreenMirror.shared.dark[deviceID], phone.process === process else { return }
                // Nothing keeps the screen dark or watches for a hand any more.
                if phone.unlocked { return ScreenMirror.shared.light(deviceID, wake: false) }
                if phone.hands.isRunning { phone.hands.terminate() }
                ScreenMirror.shared.dark[deviceID] = nil
            }
        }
        // What a window sends to the phone does not show up here, only the phone's own hardware.
        let hands = Process(), events = Pipe()
        hands.executableURL = tools.adb
        hands.arguments = ["-s", serial, "shell", "-tt", "getevent", "-lq"]
        hands.standardInput = FileHandle.nullDevice
        hands.standardOutput = events
        hands.standardError = FileHandle.nullDevice
        events.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            let touched = Scrcpy.isTouch(String(decoding: data, as: UTF8.self))
            if data.isEmpty || touched { handle.readabilityHandler = nil }
            guard touched || data.isEmpty else { return }
            Task { @MainActor in
                guard let phone = ScreenMirror.shared.dark[deviceID], phone.hands === hands else { return }
                // An unlocked phone nobody watches is locked too.
                if touched || phone.unlocked { ScreenMirror.shared.light(deviceID, wake: touched) }
            }
        }
        guard (try? process.run()) != nil else { return }
        try? hands.run()
        dark[deviceID] = Dark(process: process, hands: hands, serial: serial, adb: tools.adb, mirrored: mirror, locksItself: locksItself)
        let limit = Task { try? await Task.sleep(for: .seconds(8)); signal.finish() }
        for await _ in started {}
        limit.cancel()
        // It presses the power button and turns the panel off half a second later.
        try? await Task.sleep(for: .milliseconds(700))
    }

    /// adb takes any device at the phone's address for the phone. Only the real one can print what goes
    /// to it over AndroMac's own session (PROTOCOL.md, `adb_proof`).
    private func prove(_ deviceID: String, wifi: Bool) async -> String {
        let proof = Data(SymmetricKey(size: .bits256).withUnsafeBytes(Array.init)).lowercaseHex
        _ = await Server.shared.send(["t": "adb_proof", "proof": proof, "wifi": wifi], to: deviceID)
        return proof
    }

    /// Before its screen opens: another device at that address could show a lock screen of its own and
    /// get the PIN typed into it. A cable needs no proof, and a phone before 2.0 has none (`apps`). One
    /// that has not said what it can do since AndroMac started has proved nothing.
    private func isThisPhone(_ deviceID: String, serial: String, adb: URL) async -> Bool {
        guard AdbOutput.isWireless(serial) else { return true }
        guard let caps = AppState.shared.devices.first(where: { $0.id == deviceID })?.caps, !caps.isEmpty else { return false }
        guard caps.contains("apps") else { return true }
        let proof = await prove(deviceID, wifi: false)
        let (_, out) = await Self.run(adb, ["-s", serial, "shell"], input: "exit\n", asking: AdbOutput.askPlain,
                                      onceItSays: { $0.contains(proof) })
        // `adb tcpip`, which the user has turned on: the screen opens, but others on the network can read along.
        if out.contains(proof), !AdbOutput.refusesPlain(out, serial: serial) {
            notes[deviceID] = String(localized: "The phone also accepts unencrypted wireless debugging, so others on this Wi-Fi could see what you type here. Do not enter a PIN or password. Restart the phone to turn that off.")
        }
        return out.contains(proof)
    }

    /// The saved PIN of a phone that is locked now. A locked phone whose screen is on goes to sleep
    /// first: it is unlocked only in the dark, with `Dark.hands` watching for somebody picking it up.
    private func pin(of deviceID: String, serial: String, tools: Tools, proof: LAContext) async -> String? {
        guard let saved = PhonePIN.isSaved(for: deviceID), saved || !Store.shared.unlockDeclined.contains(deviceID),
              dark[deviceID]?.locksItself != false,
              AdbOutput.isPrivate(serial, services: await Self.services(adb: tools.adb)),
              await Self.run(tools.adb, ["-s", serial, "shell", "dumpsys window | grep -m1 -o isKeyguardShowing=true"],
                             timeout: .seconds(3)).out.contains("isKeyguardShowing=true") else { return nil }
        proof.localizedReason = String(localized: "unlock your phone", comment: "Touch ID prompt: “AndroMac” is trying to …")
        let phone = AppState.shared.devices.first { $0.id == deviceID }?.name ?? ""
        let secret: String?
        if saved {
            secret = await PhonePIN.read(for: deviceID, context: proof)
        } else {
            let kind = await Self.run(tools.adb, ["-s", serial, "shell", "dumpsys lock_settings | grep -m1 CredentialType"],
                                      timeout: .seconds(3)).out
            secret = await PINWindow.ask(for: deviceID, name: AppState.displayName(phone) ?? phone, pattern: kind.contains("PATTERN"))
        }
        if !saved, secret == nil { Store.shared.unlockDeclined.append(deviceID) }
        guard let secret else { return nil }
        // Anybody can type something; only the saved PIN came out through Touch ID.
        if saved { lastConfirmed = Date() }
        if dark[deviceID] == nil {
            _ = await Self.run(tools.adb, ["-s", serial, "shell", "input", "keyevent", "KEYCODE_SLEEP"], timeout: .seconds(3))
            try? await Task.sleep(for: .milliseconds(300))
        }
        return secret
    }

    private func unlock(_ deviceID: String, with secret: String) async {
        guard let phone = dark[deviceID], phone.hands.isRunning, let script = Scrcpy.unlockScript(secret) else { return }
        // Before the first key: a finger on the phone meanwhile must already lock it again.
        dark[deviceID]?.unlocked = true
        let typing = Shell()
        dark[deviceID]?.typing = typing
        let proof = await prove(deviceID, wifi: AdbOutput.isWireless(phone.serial))
        let (_, out) = await Self.run(phone.adb, ["-s", phone.serial, "shell"], timeout: .seconds(15),
                                      input: script, through: typing, asking: AdbOutput.askPlain,
                                      onceItSays: { $0.contains(proof) && AdbOutput.refusesPlain($0, serial: phone.serial) })
        // Somebody picked the phone up meanwhile, and `light` has locked it.
        guard dark[deviceID]?.process === phone.process else { return }
        dark[deviceID]?.typing = nil
        let said = out.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard AdbOutput.refusesPlain(out, serial: phone.serial) else {
            dark[deviceID]?.unlocked = false
            notes[deviceID] = String(localized: "The phone also accepts unencrypted wireless debugging, so AndroMac did not send the PIN. Restart the phone to turn that off, or connect it with a cable.")
            return
        }
        guard said.contains(proof) else {
            dark[deviceID]?.unlocked = false
            notes[deviceID] = String(localized: "AndroMac could not make sure that this is your phone, so it did not send the PIN. Do not type it in the phone’s window either: unlock the phone itself.")
            return
        }
        if said.last == "nogrid" {
            dark[deviceID]?.unlocked = false
            notes[deviceID] = String(localized: "AndroMac could not find the pattern on the phone’s lock screen. Unlock the phone itself.")
            return
        }
        guard said.last == "locked" else { return }
        dark[deviceID]?.unlocked = false
        PhonePIN.forget(deviceID)
        notes[deviceID] = String(localized: "The saved PIN, password or pattern did not unlock the phone, so AndroMac deleted it. Unlock the phone itself, then enter the new one in Settings.")
    }

    /// Somebody touched a phone whose screen is kept off, or pressed its power button: it is theirs
    /// again. The windows stay open.
    private func light(_ deviceID: String, wake: Bool = true) {
        guard let phone = dark.removeValue(forKey: deviceID) else { return }
        phone.typing?.end()
        if phone.hands.isRunning { phone.hands.terminate() }
        Task {
            // Whoever holds it now need not be the one who unlocked it from here.
            if phone.unlocked {
                _ = await Self.run(phone.adb, ["-s", phone.serial, "shell", "input", "keyevent", "KEYCODE_SLEEP"], timeout: .seconds(3))
            }
            phone.process.terminate()
            await Task.detached { phone.process.waitUntilExit() }.value
            guard wake else { return }
            // The power button has put a phone that was awake to sleep.
            try? await Task.sleep(for: .milliseconds(500))
            _ = await Self.run(phone.adb, ["-s", phone.serial, "shell", "input", "keyevent", "KEYCODE_WAKEUP"],
                               timeout: .seconds(3))
        }
    }

    /// The last window of a phone closed: one that was asleep goes back to sleep, unless somebody
    /// has unlocked it by hand meanwhile. It sleeps before the session that keeps it dark ends,
    /// because scrcpy turns the panel of a phone that is awake on again.
    private func settle(_ deviceID: String) {
        guard let phone = dark[deviceID], !phase(deviceID).busy,
              !sessions.values.contains(where: { $0.deviceID == deviceID && !$0.sound }) else { return releaseServer() }
        dark[deviceID] = nil
        phone.typing?.end()
        if phone.hands.isRunning { phone.hands.terminate() }
        Task {
            let sleep = "input keyevent KEYCODE_SLEEP"
            _ = await Self.run(phone.adb, ["-s", phone.serial, "shell", phone.mirrored || phone.unlocked ? sleep
                : "dumpsys window | grep -q isKeyguardShowing=true && \(sleep)"], timeout: .seconds(3))
            phone.process.terminate()
            await Task.detached { phone.process.waitUntilExit() }.value
            releaseServer()
        }
    }

    private var lastConfirmed: Date?
    private var macUnlocked = ScreenMirror.login()

    /// When somebody last logged in at this Mac's screen. The app's own start says nothing: an
    /// update starts it again at any hour.
    private static func login() -> Date {
        setutxent()
        defer { endutxent() }
        var last = Date.distantPast
        while let entry = getutxent()?.pointee {
            let line = withUnsafeBytes(of: entry.ut_line) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            guard entry.ut_type == USER_PROCESS, line == "console" else { continue }
            last = max(last, Date(timeIntervalSince1970: TimeInterval(entry.ut_tv.tv_sec)))
        }
        return last
    }

    /// Touch ID or the Mac's password, when `Scrcpy.Check` wants it. A courtesy between people who
    /// share a Mac: adb on this Mac reaches the phone without it.
    private func confirmed(for deviceID: String, with proof: LAContext) async -> Bool {
        let phone = AppState.shared.devices.first { $0.id == deviceID }?.controls.system?.unlocked
        guard Store.shared.mirrorCheck.due(confirmed: lastConfirmed, macUnlocked: macUnlocked,
                                           phoneUnlocked: phone, now: Date()) else { return true }
        let reason = String(localized: "open your phone’s screen", comment: "Touch ID prompt: “AndroMac” is trying to …")
        guard await authenticated(reason, with: proof) else { return false }
        lastConfirmed = Date()
        return true
    }

    /// Whether the user may set `check`: asking less often takes the same proof as opening the phone.
    func mayChange(from old: Scrcpy.Check, to check: Scrcpy.Check) async -> Bool {
        if check == .always || old == .never { return true }
        return await authenticated(String(localized: "ask for Touch ID less often", comment: "Touch ID prompt: “AndroMac” is trying to …"))
    }

    private func authenticated(_ reason: String, with context: LAContext = LAContext()) async -> Bool {
        var problem: NSError?
        // A Mac without a password has nothing to ask for.
        if !context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &problem),
           problem?.code == LAError.passcodeNotSet.rawValue { return true }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }

    func retry(_ deviceID: String) {
        guard let request = requests[deviceID] else { return }
        phases[deviceID] = .idle
        start(deviceID: deviceID, host: request.host, title: request.title, app: request.app, sound: request.sound)
    }

    func dismiss(_ deviceID: String) {
        if !phase(deviceID).busy { phases[deviceID] = nil }
    }

    /// Closes the mirror of the phone's screen, or with `app` that app's window.
    func stop(_ deviceID: String, app: PhoneApp? = nil) {
        let key = Self.key(deviceID, app)
        restarts[key] = nil
        processes[key]?.terminate()
    }

    /// Everything open from this phone.
    func stopAll(of deviceID: String) {
        for (key, session) in sessions where session.deviceID == deviceID {
            restarts[key] = nil
            processes[key]?.terminate()
        }
    }

    func stopAll() {
        pending?.cancel()
        restarts.removeAll()
        processes.values.forEach { $0.terminate() }
        // On quit there is no time to put the phone to sleep first: its lock screen shows until the
        // phone's own timeout. One unlocked from here is locked all the same.
        for phone in dark.values {
            phone.typing?.end()
            if phone.unlocked {
                let lock = Process()
                lock.executableURL = phone.adb
                lock.arguments = ["-s", phone.serial, "shell", "input", "keyevent", "KEYCODE_SLEEP"]
                if (try? lock.run()) != nil {
                    DispatchQueue.global().asyncAfter(deadline: .now() + 2) { lock.terminate() }
                    lock.waitUntilExit()
                }
            }
            phone.process.terminate()
            if phone.hands.isRunning { phone.hands.terminate() }
        }
    }

    /// The code from the phone's "Pair device with pairing code" dialog. The dialog advertises its
    /// own port over mDNS, so the code is the only thing the user has to carry across.
    func pair(deviceID: String, code: String) {
        guard let request = requests[deviceID], let host = request.host else { return }
        let code = code.filter(\.isNumber)
        guard code.count == 6 else { return }
        phases[deviceID] = .starting
        Task {
            await ScrcpyUpdate.shared.installation?.value
            guard let tools = Tools.find(downloaded: await ScrcpyUpdate.downloaded()) else {
                phases[deviceID] = .notInstalled
                return
            }
            await ensureServer(tools.adb)
            // The pairing service can take a moment to show up after the dialog opens.
            var service: String?
            for attempt in 0..<3 where service == nil {
                if attempt > 0 { try? await Task.sleep(for: .seconds(1)) }
                service = await Self.services(adb: tools.adb)
                    .first { $0.type == "_adb-tls-pairing._tcp" && $0.host == host }?.address
            }
            guard let service else { phases[deviceID] = .needsPairing; releaseServer(); return }
            let (_, out) = await Self.run(tools.adb, ["pair", service, code])
            guard out.contains("Successfully paired") else {
                phases[deviceID] = .failed(String(localized: "The code did not match. Open a new code on the phone and try again."))
                releaseServer()
                return
            }
            // adb connects to a freshly paired phone on its own; give it a moment to do so.
            try? await Task.sleep(for: .seconds(1))
            phases[deviceID] = .idle
            start(deviceID: deviceID, host: host, title: request.title, app: request.app, sound: request.sound)
        }
    }

    /// The phone reports its Wireless debugging switch (`system.wireless_debugging`). Turning it on
    /// while the Mac is waiting for exactly that continues the start without another click.
    func phoneReported(deviceID: String, wirelessDebugging: Bool) {
        guard wirelessDebugging, phase(deviceID) == .needsDebugging else { return }
        retry(deviceID)
    }

    /// The picture on the phone's home screen, small and as a JPEG. Android gives it to adb, not to an
    /// app, so AndroMac's own copy on the phone is run by adb to print it (`WallpaperPrinter`).
    func wallpaper(host: String?) async -> Data? {
        guard let tools = Tools.find(downloaded: await ScrcpyUpdate.downloaded()) else { return nil }
        await ensureServer(tools.adb)
        defer { releaseServer() }
        guard case .success(let serial) = await Self.resolve(host: host, adb: tools.adb, asking: false) else { return nil }
        let (status, out) = await Self.run(tools.adb, ["-s", serial, "shell",
            "CLASSPATH=$(pm path dev.andromac | head -n 1 | cut -d: -f2) app_process / dev.andromac.core.WallpaperPrinter"])
        guard status == 0, out.utf8.count < 2_000_000 else { return nil }
        return Data(base64Encoded: out.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // MARK: scrcpy

    // scrcpy creates its own window after launch. Budget for a portrait window on this display.
    static var displayPixels: Int {
        guard let screen = NSScreen.main else { return 0 }
        let content = NSWindow.contentRect(forFrameRect: screen.visibleFrame, styleMask: .titled)
        return Int(content.height * screen.backingScaleFactor)
    }

    private func launch(_ session: Session, geometry: [String] = []) {
        let deviceID = session.deviceID
        let key = Self.key(deviceID, session.app, sound: session.sound)
        var quality = quality
        if !session.sound {
            let chosen = quality.mbps
            quality = quality.fitted(to: links[deviceID], displayPixels: Self.displayPixels)
            if quality.mbps < min(chosen, 16), slowSaid.insert(deviceID).inserted, notes[deviceID] == nil {
                notes[deviceID] = String(localized: "Your Wi-Fi is slow right now, so the picture has a lower quality. A 5 GHz network or a USB cable makes it sharp and smooth.")
            }
        }
        // The phone's panel is off already, and closing this window must not turn it on.
        if dark[deviceID] != nil { quality.screenOff = false }
        // Every window would play all of the phone's sound, one over the other.
        if sessions.values.contains(where: { $0.deviceID == deviceID }) { quality.audio = false }
        var args = ["--serial=\(session.serial)"]
        if session.sound {
            quality.source = session.source
            args += quality.soundArguments
        } else {
            args.append("--window-title=\(session.title)")
            args += geometry
            args += quality.arguments(displayPixels: Self.displayPixels,
                                      capabilities: capabilities[deviceID] ?? .init(display: "", encoders: ""),
                                      app: session.app != nil)
            if let app = session.app {
                // Nearly as tall as the display, with room to see that it is a window.
                let height = Self.displayPixels * 9 / 10
                args += Scrcpy.appArguments(app, height: height)
                if geometry.isEmpty, let screen = NSScreen.main {
                    // shortcut: takes 9:19.5 for the phone's shape; ask the phone if tablets overlap.
                    let width = Double(height) / screen.backingScaleFactor * 9 / 19.5
                    let area = screen.visibleFrame
                    args.append("--window-x=\(Scrcpy.windowX(slot: session.slot, width: width, in: area.minX...area.maxX))")
                }
            }
            // AndroMac carries the clipboard, under the user's switches: it holds passwords back,
            // and with Clipboard off nothing is copied across. ⌘V in the window still pastes.
            args.append("--no-clipboard-autosync")
        }

        let process = Process()
        process.executableURL = session.tools.scrcpy
        process.arguments = args
        process.environment = session.tools.environment(icon: session.app.flatMap { IconCache.shared.dockIconFolder(for: $0.pkg) },
                                                        hidden: session.sound)
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        process.standardInput = FileHandle.nullDevice

        // Only the last error line is kept, to say why a start failed. scrcpy logs no content.
        let lastError = LastLine()
        output.fileHandleForReading.readabilityHandler = { handle in
            guard lastError.feed(handle.availableData) else { return }
            Task { @MainActor in
                // Started again for a new quality, it keeps its place behind or in front.
                if geometry.isEmpty, !session.sound { await Self.bringForward(process.processIdentifier) }
                try? await Task.sleep(for: .seconds(1))
                ScreenMirror.shared.launched(key)
            }
        }
        process.terminationHandler = { process in
            output.fileHandleForReading.readabilityHandler = nil
            let status = process.terminationStatus
            let reason = process.terminationReason
            Task { @MainActor in
                ScreenMirror.shared.finished(key, status: status, reason: reason, error: lastError.value)
            }
        }
        do {
            try process.run()
            sessions[key] = session
            processes[key] = process
            launching[deviceID] = key
            // A phone that never answers must not keep the button off.
            Task {
                try? await Task.sleep(for: .seconds(15))
                launched(key)
            }
        } catch {
            phases[deviceID] = .failed(error.localizedDescription)
            settle(deviceID)
        }
    }

    /// The window in front and with the keyboard. macOS lets only the app in use hand that on, and
    /// AndroMac, with its panel closed, is not: scrcpy's own request was refused and its window
    /// opened behind the others.
    private static func bringForward(_ pid: pid_t) async {
        // Over Wi-Fi the first picture, and with it the window, can take several seconds.
        for _ in 0..<200 where Self.geometry(pid: pid).isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        for _ in 0..<4 {
            NSApp.activate()
            for _ in 0..<10 where !NSApp.isActive { try? await Task.sleep(for: .milliseconds(30)) }
            NSApp.yieldActivation(to: app)
            app.activate(from: .current, options: .activateAllWindows)
            try? await Task.sleep(for: .milliseconds(150))
            if app.isActive || app.isTerminated { return }
        }
        // macOS may refuse an app that was not in front itself; with "Control this Mac" it does not.
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }

    private func launched(_ key: String) {
        guard let deviceID = launching.first(where: { $0.value == key })?.key else { return }
        launching[deviceID] = nil
        if phase(deviceID) == .starting { phases[deviceID] = notes.removeValue(forKey: deviceID).map(Phase.failed) }
        // Only a start that failed opens the window; what ends hours later must not take the keyboard.
        if processes[key] != nil { requests[deviceID]?.fromMenu = false }
    }

    /// 0 is the window being closed, 2 the phone going away mid-session; neither is worth a message.
    private func finished(_ key: String, status: Int32, reason: Process.TerminationReason, error: String?) {
        processes[key] = nil
        launched(key)
        guard let session = sessions.removeValue(forKey: key) else { return }
        if let geometry = restarts.removeValue(forKey: key) {
            launch(session, geometry: geometry)
            return
        }
        if status != 0, status != 2, reason != .uncaughtSignal, !phase(session.deviceID).busy {
            phases[session.deviceID] = .failed(error ?? String(localized: "Screen mirroring stopped unexpectedly."))
        }
        settle(session.deviceID)
    }

    // MARK: finding the phone in adb

    enum Problem: Error {
        case debugging, pairing, approval

        var phase: Phase {
            switch self {
            case .debugging: return .needsDebugging
            case .pairing: return .needsPairing
            case .approval: return .needsApproval
            }
        }
    }

    /// Which adb serial is this phone. AndroMac knows the phone by the address its session came
    /// from, so every route is matched against that address; a cable is matched by asking the
    /// phone for its own address. With no address to go on, a single device is taken as it.
    /// The adb server is already running (`ensureServer`).
    /// With `asking: false` only the ways that cannot bring up a question on the phone are tried.
    nonisolated static func resolve(host: String?, adb: URL, asking: Bool = true) async -> Result<String, Problem> {
        var devices = AdbOutput.devices(await run(adb, ["devices"]).out)
        let services = await self.services(adb: adb)

        if let host {
            if let serial = AdbOutput.ready(devices, at: host, services: services) { return .success(serial) }

            // `_adb._tcp` is a phone left in `adb tcpip` mode that announces itself; it still asks
            // the user to allow this Mac on first contact.
            if let connect = services.first(where: {
                ($0.type == "_adb-tls-connect._tcp" || asking && $0.type == "_adb._tcp") && $0.host == host
            }) {
                let (_, out) = await run(adb, ["connect", connect.address])
                if out.contains("connected to") { return .success(connect.address) }
                return .failure(.pairing)
            }
            if services.contains(where: { $0.type == "_adb-tls-pairing._tcp" && $0.host == host }) {
                return .failure(.pairing)
            }
            guard asking else { return .failure(.debugging) }
            // `adb tcpip 5555`, the pre-Android 11 way, survives until the phone reboots.
            let (_, out) = await run(adb, ["connect", "\(host):5555"], timeout: .seconds(3))
            if out.contains("connected to") {
                devices = AdbOutput.devices(await run(adb, ["devices"]).out)
                if let serial = AdbOutput.ready(devices, at: host, services: services) { return .success(serial) }
            }
        }

        let cabled = devices.filter { $0.state == "device" }
        if let host {
            for device in cabled {
                let (_, out) = await run(adb, ["-s", device.serial, "shell", "ip", "-4", "-o", "addr"])
                if out.contains("inet \(host)/") { return .success(device.serial) }
            }
        }
        // Only when the phone's address is unknown. With a known address that matched nothing,
        // the one device adb does have is some other phone, and mirroring it under this phone's
        // name would hand the user control of the wrong device.
        if host == nil, cabled.count == 1 { return .success(cabled[0].serial) }
        if devices.contains(where: { $0.state == "unauthorized" }) { return .failure(.approval) }
        return .failure(.debugging)
    }

    nonisolated static func services(adb: URL) async -> [AdbOutput.Service] {
        AdbOutput.services(await run(adb, ["mdns", "services"]).out)
    }

    /// Runs an adb command and returns its combined output. A command that hangs, which `connect`
    /// to a silent address can, is killed after `timeout`.
    ///
    /// `input` goes to the shell only once what the device has printed satisfies `onceItSays`.
    ///
    /// The output goes to a temporary file rather than a pipe: any adb command may fork the adb
    /// server, which inherits the descriptor and lives on, and a pipe read would then wait for
    /// the daemon forever. A file is simply read once the command itself has exited.
    nonisolated static func run(_ tool: URL, _ args: [String], timeout: Duration = .seconds(15),
                                environment: [String: String] = Tools.baseEnvironment,
                                input: String? = nil, through shell: Shell? = nil, asking question: String = "",
                                onceItSays proven: @escaping @Sendable (String) -> Bool = { _ in true }) async -> (status: Int32, out: String) {
        await Task.detached {
            let file = FileManager.default.temporaryDirectory
                .appendingPathComponent("andromac-adb-\(UUID().uuidString).txt")
            guard FileManager.default.createFile(atPath: file.path, contents: nil),
                  let output = try? FileHandle(forWritingTo: file) else { return (-1, "") }
            defer {
                try? output.close()
                try? FileManager.default.removeItem(at: file)
            }
            let process = Process()
            process.executableURL = tool
            process.arguments = args
            process.environment = environment
            let typed = input.map { _ in Pipe() }
            process.standardInput = typed ?? FileHandle.nullDevice
            process.standardOutput = output
            process.standardError = output
            do { try process.run() } catch { return (-1, error.localizedDescription) }
            if let typed, let input {
                let pipe = typed.fileHandleForWriting
                _ = fcntl(pipe.fileDescriptor, F_SETNOSIGPIPE, 1)
                var said = ""
                // Again for a moment: the proof is on its way to the phone at the same time.
                for turn in 0..<100 where process.isRunning && !proven(said) {
                    if turn % 8 == 0 { try? pipe.write(contentsOf: Data("\(question); dumpsys activity service dev.andromac/.net.LinkService\n".utf8)) }
                    usleep(50_000)
                    said = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
                }
                // In the same shell: another connection could end somewhere else.
                if proven(said) { shell?.write(input, to: pipe, of: process) }
                try? pipe.close()
            }
            let kill = DispatchWorkItem { process.terminate() }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout.seconds, execute: kill)
            process.waitUntilExit()
            kill.cancel()
            let data = (try? Data(contentsOf: file)) ?? Data()
            return (process.terminationStatus, String(decoding: data, as: UTF8.self))
        }.value
    }

    /// What reaches this Mac from the phone, tried for a second and a half, in megabits a second; nil when nothing does.
    private nonisolated static func speed(adb: URL, serial: String) async -> Double? {
        await Task.detached {
            let process = Process(), output = Pipe()
            process.executableURL = adb
            // Random, so that nothing on the way can squeeze it.
            process.arguments = ["-s", serial, "exec-out", "timeout 3 dd if=/dev/urandom bs=32768 2>/dev/null"]
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            defer { process.terminate() }
            guard !output.fileHandleForReading.availableData.isEmpty else { return nil }
            // The middle one of five quarters of a second. The first is left out: it starts slowly, and then
            // comes at once what had piled up, which looked like twice the speed.
            var quarters = [Double]()
            for _ in 0..<6 {
                let start = ContinuousClock.now
                var bytes = 0
                while start.duration(to: .now) < .milliseconds(250) {
                    let data = output.fileHandleForReading.availableData
                    if data.isEmpty { return nil }
                    bytes += data.count
                }
                quarters.append(Double(bytes) * 8 / 1_000_000 / start.duration(to: .now).seconds)
            }
            return quarters.dropFirst().sorted()[2]
        }.value
    }

    // MARK: tools

    struct Tools {
        let scrcpy: URL
        let adb: URL
        /// Set for the bundled copy; a Homebrew scrcpy knows where its own server and icon are.
        let server: URL?

        /// scrcpy takes the Dock icon, `scrcpy.png`, from a folder. Its own is next to its server;
        /// an app's window has the app's (`IconCache.dockIconFolder`).
        /// `hidden` for one without a window: it took a second AndroMac icon in the Dock.
        func environment(icon: URL? = nil, hidden: Bool = false) -> [String: String] {
            var env = Tools.baseEnvironment
            if hidden { env["SDL_MAC_BACKGROUND_APP"] = "1" }
            env["ADB"] = adb.path
            if let server { env["SCRCPY_SERVER_PATH"] = server.path }
            if let folder = icon ?? server?.deletingLastPathComponent() { env["SCRCPY_ICON_DIR"] = folder.path }
            return env
        }

        private static func isGoogles(_ adb: URL) -> Bool {
            var code: SecStaticCode?, google: SecRequirement?
            return SecStaticCodeCreateWithPath(adb.resolvingSymlinksInPath() as CFURL, [], &code) == errSecSuccess
                && SecRequirementCreateWithString(#"identifier "adb" and anchor apple generic and certificate leaf[subject.OU] = "EQHXZ8M8AV""# as CFString, [], &google) == errSecSuccess
                && code.map { SecStaticCodeCheckValidity($0, SecCSFlags(rawValue: kSecCSStrictValidate), google) == errSecSuccess } == true
        }

        /// A menu bar app starts with launchd's PATH, which has no Homebrew in it.
        nonisolated static var baseEnvironment: [String: String] {
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "/usr/bin:/bin")
            return env
        }

        /// Prefer a verified update, then the bundle, then Homebrew. adb is the one already on the machine
        /// when there is one (Homebrew, the Android SDK), the bundled copy otherwise: two adb
        /// clients of different versions each kill the other's server on port 5037, which would
        /// drop Android Studio's devices, or this mirror when Studio takes its server back.
        static func find(downloaded: URL? = nil) -> Tools? {
            let files = FileManager.default
            let home = files.homeDirectoryForCurrentUser.path
            let sdk = ProcessInfo.processInfo.environment["ANDROID_HOME"] ?? "\(home)/Library/Android/sdk"
            let first = { (paths: [String]) in
                paths.first { files.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
            }
            // Any program of this user can write to the SDK's folder, and adb carries the phone's PIN.
            let systemAdb = ["/opt/homebrew/bin/adb", "/usr/local/bin/adb", "\(sdk)/platform-tools/adb"]
                .map(URL.init(fileURLWithPath:)).first { files.isExecutableFile(atPath: $0.path) && isGoogles($0) }
            if let downloaded {
                return Tools(scrcpy: downloaded.appendingPathComponent("scrcpy"),
                             adb: systemAdb ?? downloaded.appendingPathComponent("adb"),
                             server: downloaded.appendingPathComponent("scrcpy-server"))
            }
            if let scrcpy = Bundle.main.url(forAuxiliaryExecutable: "scrcpy"),
               let bundledAdb = Bundle.main.url(forAuxiliaryExecutable: "adb"),
               let server = Bundle.main.url(forResource: "scrcpy-server", withExtension: nil) {
                return Tools(scrcpy: scrcpy, adb: systemAdb ?? bundledAdb, server: server)
            }
            guard let scrcpy = first(["/opt/homebrew/bin/scrcpy", "/usr/local/bin/scrcpy"]),
                  let adb = systemAdb
            else { return nil }
            return Tools(scrcpy: scrcpy, adb: adb, server: nil)
        }
    }
}

/// The last `ERROR:` line scrcpy printed and whether it reached the phone, fed from the pipe's reader thread.
private final class LastLine: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = ""
    private var last: String?
    private var connected = false

    var value: String? { lock.withLock { last } }

    /// True once, when scrcpy names the phone it is running on.
    func feed(_ data: Data) -> Bool {
        lock.withLock {
            let before = connected
            buffer += String(decoding: data, as: UTF8.self)
            let lines = buffer.split(separator: "\n", omittingEmptySubsequences: false)
            buffer = String(lines.last ?? "")
            for line in lines.dropLast() {
                if line.contains("INFO: Device:") { connected = true }
                if line.hasPrefix("ERROR:") { last = line.dropFirst("ERROR:".count).trimmingCharacters(in: .whitespaces) }
            }
            return connected && !before
        }
    }
}

private extension Duration {
    var seconds: Double { Double(components.seconds) + Double(components.attoseconds) / 1e18 }
}
