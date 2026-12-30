// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import os
import CoreWLAN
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
        /// The phone is locked. It opens here by itself once its owner has unlocked it.
        case needsUnlock
        case failed(String)
        /// Shizuku on the phone keeps an unencrypted debugging connection open.
        case blockedByShizuku
        /// It opened, but there is a danger to know about.
        case warning(String)
        /// Something to know about what is open.
        case note(String)
        /// It opened over Wireless debugging, which this phone forgets when it restarts: may AndroMac turn it on there?
        case offersSwitch

        var busy: Bool { self == .starting || self == .needsUnlock }
        var isNote: Bool { if case .note = self { true } else { self == .offersSwitch } }
    }

    @Published private(set) var phases: [String: Phase] = [:] {
        didSet {
            // A start from a menu has nothing on screen to say why it failed: the phone's page opens and does.
            for (id, phase) in phases where phase != oldValue[id] && phase != .idle && phase != .starting && !phase.isNote && requests[id]?.fromMenu == true {
                requests[id]?.fromMenu = false
                Task { AppState.shared.showPhone(id) }
            }
            for id in Set(phases.keys).union(oldValue.keys) where phases[id] != oldValue[id] { follow(id) }
        }
    }

    /// The code on screen for a phone that still has to be paired.
    @Published private(set) var invitations: [String: AdbInvitation] = [:]
    /// Looking for a phone that is being set up right now.
    private var waits: [String: Task<Void, Never>] = [:]
    /// Phones that should have turned Wireless debugging on by themselves and have not: their user has to.
    @Published private(set) var stuck = Set<String>()

    /// The windows on screen, by `key`: the mirror of a phone's screen, and each app opened from it.
    @Published private(set) var open = Set<String>()

    var inUse: Bool { !processes.isEmpty || CallVoice.shared.busy || phases.values.contains(where: \.busy) }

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
                    Self.close(process)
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
        /// Its scrcpy listens through the phone's microphone.
        var hears = false
    }
    private var sessions = [String: Session]()
    private var restarts = [String: [String]]()

    /// What a network change closed, until the phone is back (`reconnected`).
    private struct Lost {
        let app: PhoneApp?
        let sound: Bool
        let title: String
        let place: [String]
        let at = Date()
    }
    private var lost = [String: [Lost]]()
    /// Where each window was when its phone's link went, by `key`. It can close before or after that is noticed.
    private var places = [String: [String]]()
    /// When each phone came back.
    private var back = [String: Date]()

    /// The link to a phone went without anybody ending it.
    func linkLost(_ deviceID: String) {
        // The phone takes its microphone back at the same moment.
        if CallVoice.shared.isOn(deviceID) { CallVoice.shared.stop() }
        for (key, session) in sessions where session.deviceID == deviceID && !session.sound {
            if let process = processes[key] { places[key] = Self.geometry(pid: process.processIdentifier) }
        }
    }

    /// Opens again what a network change closed. Over a dead connection scrcpy only shows its last picture, so
    /// each window that is still there has to answer first.
    private func resume(_ deviceID: String) async {
        for (key, session) in sessions where session.deviceID == deviceID && AdbOutput.isWireless(session.serial) {
            guard await Self.run(session.tools.adb, ["-s", session.serial, "shell", ":"], timeout: .seconds(3)).status != 0,
                  let process = processes[key] else { continue }
            forget(key, session, place: Self.geometry(pid: process.processIdentifier))
            Self.close(process)
            _ = await Self.run(session.tools.adb, ["-s", session.serial, "reconnect"], timeout: .seconds(3))
            // `start` opens nothing beside one that is still closing.
            for _ in 0..<50 where processes[key] === process { try? await Task.sleep(for: .milliseconds(100)) }
        }
        let before = stops[deviceID]
        for one in lost.removeValue(forKey: deviceID) ?? [] where one.at.timeIntervalSinceNow > -120 {
            for _ in 0..<150 where phase(deviceID).busy { try? await Task.sleep(for: .milliseconds(100)) }
            guard stops[deviceID] == before, let phone = AppState.shared.devices.first(where: { $0.id == deviceID }) else { return }
            start(deviceID: deviceID, host: phone.host, title: one.title, app: one.app, sound: one.sound, place: one.place)
        }
    }

    private func forget(_ key: String, _ session: Session, place: [String]) {
        sessions[key] = nil
        lost[session.deviceID, default: []].append(Lost(app: session.app, sound: session.sound, title: session.title, place: place))
    }

    /// A window with a still picture heeds the signal only at its next event, which may never come: it also gets
    /// the Quit that wakes it.
    private static func close(_ process: Process) {
        process.terminate()
        NSRunningApplication(processIdentifier: process.processIdentifier)?.terminate()
    }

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
    /// A `.warning` also opens the phone's page when the start came from a menu.
    private var notes: [String: Phase] = [:]
    /// What the Wi-Fi to a phone carried when its first window opened, in megabits a second.
    private var links: [String: Double] = [:]
    /// Phones that were on 2.4 GHz then.
    private var slowBand: Set<String> = []
    /// Phones whose slow Wi-Fi has been mentioned: once is enough.
    private var slowSaid: Set<String> = []
    /// Phones whose old Android has been mentioned (`unpatched`).
    private var holeSaid: Set<String> = []
    /// The adb server this app started, if it started one. adb daemonizes and outlives both scrcpy
    /// and AndroMac, keeping its USB and mDNS watchers and its link to the phone; one this app
    /// started is stopped when the last mirror ends. A server someone else started is left alone.
    private var ownedServers: Set<Adb> = []
    /// Phones whose screen was off when their first window opened, and the session that keeps it off.
    private struct Dark {
        let process: Process
        /// Reads the phone's touchscreen and buttons, to notice somebody picking it up.
        let hands: Process
        let serial: String
        let adb: Adb
        /// The phone's own screen was open too, so it may have been unlocked from here.
        var mirrored: Bool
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
                ScreenMirror.shared.releaseServer(quitting: true)
            }
        }
    }

    /// Start the adb server if none is running, and remember that it is ours.
    private func ensureServer(_ adb: Adb, for host: String? = nil) async {
        let (_, out) = await Self.run(adb, ["start-server"], timeout: .seconds(8))
        // The one on a port of its own is this app's in any case, also when it outlived a crash.
        if adb.port != nil || out.contains("daemon started successfully") { ownedServers.insert(adb) }
        // A new one hears of the phones on the network a moment later. Asked at once, it knew none.
        guard let host, out.contains("daemon started successfully") else { return }
        let start = ContinuousClock.now
        while start.duration(to: .now) < .seconds(3), await !Self.services(adb: adb).contains(where: { $0.host == host }),
              await AdbOutput.devices(Self.run(adb, ["devices"], timeout: .seconds(4)).out).isEmpty {
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    /// Where a phone's windows go over Wi-Fi. adb waits for an answer after every packet unless its server
    /// was started with `ADB_BURST_MODE`: at 8 Mb/s that lost every fifth picture and fell a second behind.
    /// A server somebody else started, Android Studio for one, has it off and stays as it is; the phone is
    /// then reached through a second one.
    private func withoutWaiting(_ serial: String, host: String?, adb: Adb) async -> (serial: String, adb: Adb) {
        guard AdbOutput.isWireless(serial),
              await !Self.run(adb, ["server-status"], timeout: .seconds(3)).out.contains("burst_mode: true") else { return (serial, adb) }
        // Known by its name on the network, and adb's list of those is often empty: the port is the one that
        // server is connected to.
        var found = serial.contains(":") ? serial : nil
        if found == nil, let host {
            found = AdbOutput.address(of: host, lsof: await Self.run(URL(filePath: "/usr/sbin/lsof"),
                ["-nP", "-a", "-c", "adb", "-iTCP@\(host)", "-sTCP:ESTABLISHED", "-Fn"], timeout: .seconds(3)).out)
        }
        guard let address = found else { return (serial, adb) }
        let own = Adb(url: adb.url, port: Adb.ownPort)
        await ensureServer(own)
        guard await Self.run(own, ["connect", address], timeout: .seconds(5)).out.contains("connected to") else { return (serial, adb) }
        return (address, own)
    }

    /// Stop the adb servers this app started once nothing uses them.
    private func releaseServer(quitting: Bool = false) {
        // At quit the windows have been told to close, but not yet heard of here.
        guard quitting || !CallVoice.shared.busy && processes.isEmpty && dark.isEmpty && waits.isEmpty && !phases.values.contains(where: \.busy) else { return }
        for adb in ownedServers {
            let process = Process()
            process.executableURL = adb.url
            process.arguments = ["kill-server"]
            process.environment = adb.environment
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
        }
        ownedServers = []
    }

    private static let notSure = Phase.failed(String(localized: "AndroMac could not make sure that this is your phone, so it did not open its screen. Try again, or connect the phone with a cable."))

    func phase(_ deviceID: String) -> Phase { phases[deviceID] ?? .idle }

    // MARK: entry points

    func toggle(deviceID: String, host: String?, title: String, fromMenu: Bool = false) {
        if processes[deviceID] != nil { stop(deviceID) } else { start(deviceID: deviceID, host: host, title: title, fromMenu: fromMenu) }
    }

    /// The phone's sound on this Mac's speakers, without its screen.
    func toggleSound(of deviceID: String, host: String?, title: String, fromMenu: Bool = false) {
        if let process = processes[Self.key(deviceID, nil, sound: true)] { Self.close(process) }
        else { start(deviceID: deviceID, host: host, title: title, sound: true, fromMenu: fromMenu) }
    }

    /// The phone's whole screen, or with `app` that app in a window of its own. An app that is
    /// open already comes to the front instead.
    func start(deviceID: String, host: String?, title: String, app: PhoneApp? = nil, sound: Bool = false, fromMenu: Bool = false, place: [String]? = nil, again: Bool = false, stopsShizuku: Bool = false) {
        if app != nil, let process = processes[Self.key(deviceID, app)] {
            Task { await Self.bringForward(process.processIdentifier) }
            return
        }
        guard !phase(deviceID).busy, processes[Self.key(deviceID, app, sound: sound)] == nil else { return }
        requests[deviceID] = (host, title, app, sound, fromMenu)
        stuck.remove(deviceID)
        // Without its address `resolve` would take the one phone adb has, which cannot be this one.
        if AppState.shared.devices.first(where: { $0.id == deviceID })?.remote == true {
            phases[deviceID] = .away
            return
        }
        phases[deviceID] = .starting
        let source = quality.source
        let before = stops[deviceID]
        Task {
            // Once stopped, the phase is another start's.
            @MainActor func end(_ phase: Phase?) {
                if stops[deviceID] == before { phases[deviceID] = phase }
                settle(deviceID)
            }
            await ScrcpyUpdate.shared.installation?.value
            guard let installed = await Tools.current() else { return end(.notInstalled) }
            await ensureServer(installed.adb, for: host)
            switch await Self.resolve(host: host, adb: installed.adb) {
            case .success(let found):
                let adb: Adb, serial: String
                switch await way(to: deviceID, host: host, found: found, adb: installed.adb, stopsShizuku: stopsShizuku, wanted: { stops[deviceID] == before }) {
                case .open(let to, let at): (adb, serial) = (to, at)
                case .unencrypted(let shizuku): return end(shizuku ? .blockedByShizuku : .failed(Self.unencrypted(shizuku: false)))
                case .stranger: return end(Self.notSure)
                case .gone: return end(.needsDebugging)
                case .closed: return end(.failed(Self.allowAgain))
                }
                let tools = Tools(scrcpy: installed.scrcpy, adb: adb, server: installed.server)
                if AdbOutput.isWireless(serial), let danger = Self.unpatched(deviceID), holeSaid.insert(deviceID).inserted { notes[deviceID] = .warning(danger) }
                // First the phone's lock, then this Mac's: a phone unlocked just now needs no Touch ID as well.
                // The sound a phone plays shows nothing and controls nothing. Its microphone listens.
                // What was open goes on (`resume`).
                if place == nil, !sound, await !unlocked(deviceID, serial: serial, adb: tools.adb, before: before) {
                    return end(.failed(String(localized: "Your phone stayed locked. Unlock it and try again.")))
                }
                if place == nil, !sound || source != "output", await !confirmed(for: deviceID) { return end(nil) }
                if !sound { await wake(deviceID, serial: serial, tools: tools, mirror: app == nil) }
                // Side by side: none of them waits for another's answer.
                let ownScreen = !sound && app == nil
                // What the phone can show, for the settings: asked once, and again with its own screen.
                let ask = !sound && (app == nil || capabilities[deviceID] == nil)
                // Beside a window that is open it would measure what that one leaves, and disturb it.
                let first = !sound && !sessions.values.contains { $0.deviceID == deviceID }
                async let link = first && AdbOutput.isWireless(serial) ? Self.speed(adb: tools.adb, serial: serial) ?? 0 : nil
                // An open phone can still show its lock screen: with no lock set, or one that Extend Unlock keeps
                // open. Android takes it away for those only.
                async let keyguard = ownScreen ? Self.run(tools.adb, ["-s", serial, "shell", "wm dismiss-keyguard"], timeout: .seconds(3)).status : 0
                async let display = ask ? Self.run(tools.adb, ["-s", serial, "shell", "dumpsys display | grep supportedModes"],
                                                         timeout: .seconds(3)).out : ""
                if ask {
                    // A phone's encoders change with its Android at most, and asking takes two seconds.
                    let android = Store.shared.device(id: deviceID)?.about?.os ?? ""
                    var codecs = Store.shared.phoneCodecs[deviceID].flatMap { $0.first == android ? Array($0.dropFirst()) : nil } ?? []
                    if codecs.isEmpty {
                        codecs = Scrcpy.Capabilities.codecs(await Self.run(tools.scrcpy, ["--serial=\(serial)", "--list-encoders"],
                                                                           environment: tools.environment()).out)
                        if !codecs.isEmpty { Store.shared.phoneCodecs[deviceID] = [android] + codecs }
                    }
                    capabilities[deviceID] = await Scrcpy.Capabilities(display: display, codecs: codecs)
                }
                _ = await keyguard
                let carried = await link
                if first {
                    links[deviceID] = carried
                    let band = carried == nil ? "" : await Self.run(tools.adb, ["-s", serial, "shell", "cmd wifi status | grep -m1 -o 'Frequency: 24'"],
                                                                    timeout: .seconds(3)).out
                    if band.contains("24") { slowBand.insert(deviceID) } else { slowBand.remove(deviceID) }
                }
                // The waits above can take minutes: the address may be somebody else's by now.
                let trust = await isThisPhone(deviceID, serial: serial, adb: tools.adb)
                guard trust == .yes else { return end(trust == .plain ? .failed(Self.unencrypted(shizuku: false)) : Self.notSure) }
                guard stops[deviceID] == before else { return end(nil) }
                let taken = Set(sessions.values.filter { $0.app != nil }.map(\.slot))
                if notes[deviceID] == nil, AdbOutput.isWireless(serial), !UserDefaults.standard.bool(forKey: Self.declined),
                   AppState.shared.devices.first(where: { $0.id == deviceID })?.controls.system?.debuggingSwitch == false {
                    notes[deviceID] = .offersSwitch
                }
                launch(Session(deviceID: deviceID, app: app, sound: sound, source: source, serial: serial,
                               title: app?.label ?? title, tools: tools, slot: (0...).first { !taken.contains($0) } ?? 0), geometry: place ?? [])
            case .failure(let problem):
                end(problem.phase)
                // What "Open on phone" does. A window that comes back by itself bothers nobody at the phone.
                if problem == .debugging, !again, let phone = AppState.shared.devices.first(where: { $0.id == deviceID }), phone.caps.contains("debugging"),
                   place == nil || phone.controls.system?.debuggingSwitch == true {
                    await Self.openDebugging(on: deviceID)
                }
            }
        }
    }

    /// Waits for the owner to unlock a locked phone, which lights up and asks for it. Its apps would open
    /// here without that, on a display adb may leave unlocked, but nobody expects that of a locked phone.
    private func unlocked(_ deviceID: String, serial: String, adb: Adb, before: Int?) async -> Bool {
        let locked = "dumpsys trust | grep '(current)' | grep -q deviceLocked=1"
        let answer = await Self.run(adb, ["-s", serial, "shell", "if \(locked); then echo locked; input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard; else echo open; fi"],
                                    timeout: .seconds(5)).out
        guard answer.contains("locked") else { return answer.contains("open") }
        guard stops[deviceID] == before else { return false }
        phases[deviceID] = .needsUnlock
        for _ in 0..<30 {
            let (_, out) = await Self.run(adb, ["-s", serial, "shell", "for i in 1 2 3 4 5; do \(locked) || { echo open; exit; }; sleep 0.4; done"],
                                          timeout: .seconds(8))
            guard stops[deviceID] == before else { return false }
            if out.contains("open") {
                unlockedForMac[deviceID] = Date()
                phases[deviceID] = .starting
                return true
            }
        }
        return false
    }

    /// A sleeping phone renders no frames until something wakes it, and the window stays black
    /// meanwhile. One whose screen is off keeps it off while its windows are open (`darkArguments`).
    /// Only a phone that is not locked comes here (`unlocked`).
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
        process.arguments = ["--serial=\(serial)"] + Scrcpy.darkArguments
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
                if phone.hands.isRunning { phone.hands.terminate() }
                ScreenMirror.shared.dark[deviceID] = nil
            }
        }
        // What a window sends to the phone does not show up here, only the phone's own hardware.
        let hands = Process(), events = Pipe()
        hands.executableURL = tools.adb.url
        hands.environment = tools.adb.environment
        hands.arguments = ["-s", serial, "shell", "-tt", "getevent", "-lq"]
        hands.standardInput = FileHandle.nullDevice
        hands.standardOutput = events
        hands.standardError = FileHandle.nullDevice
        events.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            let touched = Scrcpy.isTouch(String(decoding: data, as: UTF8.self))
            if data.isEmpty || touched { handle.readabilityHandler = nil }
            guard touched else { return }
            Task { @MainActor in
                if ScreenMirror.shared.dark[deviceID]?.hands === hands { ScreenMirror.shared.light(deviceID) }
            }
        }
        guard (try? process.run()) != nil else { return }
        try? hands.run()
        dark[deviceID] = Dark(process: process, hands: hands, serial: serial, adb: tools.adb, mirrored: mirror)
        let limit = Task { try? await Task.sleep(for: .seconds(8)); signal.finish() }
        for await _ in started {}
        limit.cancel()
        // It presses the power button and turns the panel off half a second later.
        try? await Task.sleep(for: .milliseconds(700))
    }

    private var answers = [String: (proof: String, plain: Bool)]()

    func phoneProved(_ deviceID: String, proof: String, plain: Bool) { answers[deviceID] = (proof, plain) }

    /// What asking the phone itself has shown about adb's connection to it. `plain`: it is the phone, but its adb also
    /// takes connections in the open.
    private enum Trust { case yes, no, plain }
    private var asking = [String: Task<Trust, Never>]()

    /// One at a time for each phone: a second proof takes the place of the first there.
    private func isThisPhone(_ deviceID: String, serial: String, adb: Adb) async -> Trust {
        while let other = asking[deviceID] { _ = await other.value }
        let task = Task {
            defer { asking[deviceID] = nil }
            return await prove(deviceID, serial: serial, adb: adb)
        }
        asking[deviceID] = task
        return await task.value
    }

    /// Before a phone's screen opens over Wi-Fi: adb takes any device at the phone's address for the phone,
    /// and what the user types in the window would go there. Only the real one can print what goes to it
    /// over AndroMac's own session (PROTOCOL.md, `adb_proof`). A device on a cable can claim the address too. A
    /// phone from 2.1 on also answers over the session, saying whether adb takes connections in the open (`adb_plain`): what it
    /// prints over adb about that, somebody in between could change. A phone before 2.0 has no proof to give (`apps`). One that has not said what it can do since AndroMac started has proved nothing.
    private func prove(_ deviceID: String, serial: String, adb: Adb) async -> Trust {
        let wireless = AdbOutput.isWireless(serial)
        let caps = AppState.shared.devices.first { $0.id == deviceID }?.caps ?? []
        guard caps.contains("apps") else {
            guard wireless else { return .yes }
            guard !caps.isEmpty else { return .no }
            return AdbOutput.takesPlain(await Self.run(adb, ["-s", serial, "shell", AdbOutput.askPlain], timeout: .seconds(3)).out, serial: serial) ? .plain : .yes
        }
        let proof = Data(SymmetricKey(size: .bits256).withUnsafeBytes(Array.init)).lowercaseHex
        _ = await Server.shared.send(["t": "adb_proof", "proof": proof], to: deviceID)
        // Again for a moment: the proof is on its way to the phone at the same time.
        let start = ContinuousClock.now
        while start.duration(to: .now) < .seconds(5) {
            let (_, out) = await Self.run(adb, ["-s", serial, "shell", "\(AdbOutput.askPlain); dumpsys activity service dev.andromac/.net.LinkService"],
                                          timeout: .seconds(3))
            if out.contains(proof), !caps.contains("adb_plain") || answers[deviceID]?.proof == proof {
                return wireless && (answers[deviceID]?.plain == true || AdbOutput.takesPlain(out, serial: serial)) ? .plain : .yes
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return .no
    }

    /// Somebody touched a phone whose screen is kept off, or pressed its power button: it is theirs
    /// again. The windows stay open.
    private func light(_ deviceID: String) {
        guard let phone = dark.removeValue(forKey: deviceID) else { return }
        if phone.hands.isRunning { phone.hands.terminate() }
        Task {
            phone.process.terminate()
            await Task.detached { phone.process.waitUntilExit() }.value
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
        if phone.hands.isRunning { phone.hands.terminate() }
        Task {
            let sleep = "input keyevent KEYCODE_SLEEP"
            _ = await Self.run(phone.adb, ["-s", phone.serial, "shell", phone.mirrored ? sleep
                : "dumpsys window | grep -q isKeyguardShowing=true && \(sleep)"], timeout: .seconds(3))
            phone.process.terminate()
            await Task.detached { phone.process.waitUntilExit() }.value
            releaseServer()
        }
    }

    private var lastConfirmed: Date?
    /// When each phone was last unlocked for a window here.
    private var unlockedForMac: [String: Date] = [:]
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
    private func confirmed(for deviceID: String) async -> Bool {
        // The phone itself tells of an unlock once an hour at most.
        let phone = [AppState.shared.devices.first { $0.id == deviceID }?.controls.system?.unlocked, unlockedForMac[deviceID]].compactMap(\.self).max()
        guard Store.shared.mirrorCheck.due(confirmed: lastConfirmed, macUnlocked: macUnlocked,
                                           phoneUnlocked: phone, now: Date()) else { return true }
        let reason = String(localized: "open your phone’s screen", comment: "Touch ID prompt: “AndroMac” is trying to …")
        guard await Self.authenticated(reason) else { return false }
        lastConfirmed = Date()
        return true
    }

    /// Whether the user may set `check`: asking less often takes the same proof as opening the phone.
    func mayChange(from old: Scrcpy.Check, to check: Scrcpy.Check) async -> Bool {
        if check == .always || old == .never { return true }
        return await Self.authenticated(String(localized: "ask for Touch ID less often", comment: "Touch ID prompt: “AndroMac” is trying to …"))
    }

    /// Touch ID, or the Mac's password.
    static func authenticated(_ reason: String) async -> Bool {
        let context = LAContext()
        var problem: NSError?
        // A Mac without a password has nothing to ask for.
        if !context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &problem),
           problem?.code == LAError.passcodeNotSet.rawValue { return true }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }

    /// `pressed`: by the user, for whom the phone is asked to turn Wireless debugging on once more.
    func retry(_ deviceID: String, pressed: Bool = false, stopsShizuku: Bool = false) {
        guard let request = requests[deviceID] else { return }
        phases[deviceID] = .idle
        start(deviceID: deviceID, host: request.host, title: request.title, app: request.app, sound: request.sound, again: !pressed, stopsShizuku: stopsShizuku)
    }

    /// The phone turns Wireless debugging on, or shows its user how.
    static func openDebugging(on deviceID: String) async {
        _ = await Server.shared.send(["t": "system_control", "cmd": "open_debugging"], to: deviceID)
    }

    func dismiss(_ deviceID: String) {
        guard phase(deviceID) != .starting else { return }
        if phase(deviceID) == .needsUnlock { stops[deviceID, default: 0] += 1 }
        if phase(deviceID) == .offersSwitch { UserDefaults.standard.set(true, forKey: Self.declined) }
        phases[deviceID] = nil
    }

    /// Closes the mirror of the phone's screen, or with `app` that app's window.
    func stop(_ deviceID: String, app: PhoneApp? = nil) {
        let key = Self.key(deviceID, app)
        restarts[key] = nil
        processes[key].map(Self.close)
    }

    /// Counts them, so that a window still on its way when everything was to close does not open after it.
    private var stops: [String: Int] = [:]

    /// Everything open from this phone.
    func stopAll(of deviceID: String) {
        stops[deviceID, default: 0] += 1
        lost[deviceID] = nil
        if phase(deviceID).busy { phases[deviceID] = nil }
        // Its notice is one that stayed behind: nothing is open here to end it.
        if !sessions.values.contains(where: { $0.deviceID == deviceID }) {
            Task { await Server.shared.send(["t": "mirror", "shows": ""], to: deviceID) }
        }
        for (key, session) in sessions where session.deviceID == deviceID {
            restarts[key] = nil
            processes[key].map(Self.close)
        }
    }

    func stopAll() {
        pending?.cancel()
        restarts.removeAll()
        processes.values.forEach(Self.close)
        // On quit there is no time to put the phone to sleep first: its lock screen shows until the
        // phone's own timeout.
        for phone in dark.values {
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
            guard let tools = await Tools.current() else {
                phases[deviceID] = .notInstalled
                return
            }
            await ensureServer(tools.adb)
            // The pairing service can take a moment to show up after the dialog opens.
            var service: String?
            for attempt in 0..<10 where service == nil {
                if attempt > 0 { try? await Task.sleep(for: .seconds(1)) }
                service = await Self.services(adb: tools.adb)
                    .first { $0.type == "_adb-tls-pairing._tcp" && $0.host == host }?.address
            }
            guard let service else {
                phases[deviceID] = .failed(String(localized: "The phone shows no pairing code. Open one there and try again."))
                releaseServer()
                return
            }
            await pair(deviceID, at: service, password: code, adb: tools.adb,
                       refused: String(localized: "The code did not match. Open a new code on the phone and try again."))
        }
    }

    private func pair(_ deviceID: String, at address: String, password: String, adb: Adb, refused: String) async {
        let (_, out) = await Self.run(adb, ["pair", address, password])
        guard out.contains("Successfully paired") else {
            phases[deviceID] = .failed(refused)
            releaseServer()
            return
        }
        // adb connects to a freshly paired phone on its own; give it a moment to do so.
        try? await Task.sleep(for: .seconds(1))
        retry(deviceID)
    }

    /// While the phone is being set up, the start goes on by itself: once the switch is on, and once the code is scanned.
    private func follow(_ deviceID: String) {
        let waited = waits.removeValue(forKey: deviceID)
        waited?.cancel()
        let phase = phase(deviceID), host = requests[deviceID]?.host
        let invitation = phase == .needsPairing ? AdbInvitation() : nil
        if invitations[deviceID] != invitation { invitations[deviceID] = invitation }
        guard phase == .needsPairing || phase == .needsDebugging, let host, !DemoMode.isOn else {
            if waited != nil { releaseServer() }
            return
        }
        waits[deviceID] = Task {
            guard let adb = await Tools.current()?.adb else { return }
            await ensureServer(adb)
            let start = ContinuousClock.now
            while start.duration(to: .now) < .seconds(300) {
                if let invitation {
                    let found = invitation.service(in: await Self.services(adb: adb))
                    if Task.isCancelled { return }
                    if let found {
                        // On its own: the next phase ends this task.
                        Task {
                            phases[deviceID] = .starting
                            await pair(deviceID, at: found.address, password: invitation.password, adb: adb,
                                       refused: String(localized: "The phone could not be paired. Scan the new code."))
                        }
                        return
                    }
                } else {
                    let found = await Self.resolve(host: host, adb: adb, asking: false)
                    if Task.isCancelled { return }
                    if case .failure(.debugging) = found {} else { return retry(deviceID) }
                    if start.duration(to: .now) > .seconds(30), !stuck.contains(deviceID) { stuck.insert(deviceID) }
                }
                do { try await Task.sleep(for: .seconds(invitation == nil ? 3 : 1)) } catch { return }
            }
            waits[deviceID] = nil
            if invitation != nil { phases[deviceID] = .failed(String(localized: "No phone scanned the code.")) }
            releaseServer()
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
    func wallpaper(of phone: AppState.DeviceState) async -> Data? {
        guard let tools = await Tools.current() else { return nil }
        await ensureServer(tools.adb)
        defer { releaseServer() }
        guard case .success(let serial) = await Self.resolve(host: phone.host, adb: tools.adb, asking: false),
              await isThisPhone(phone.id, serial: serial, adb: tools.adb) != .no else { return nil }
        let (status, out) = await Self.run(tools.adb, ["-s", serial, "shell",
            "CLASSPATH=$(pm path dev.andromac | head -n 1 | cut -d: -f2) app_process / dev.andromac.core.WallpaperPrinter"])
        guard status == 0, out.utf8.count < 2_000_000 else { return nil }
        return Data(base64Encoded: out.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static let declined = "debuggingSwitchDeclined"

    /// Lets AndroMac on the phone change where a call is heard, or takes that back. Android has no
    /// switch for it: only adb can set it. False when adb cannot reach the phone.
    func letChangeCallSound(_ allowed: Bool, on phone: AppState.DeviceState) async -> Bool {
        guard await set(["cmd", "appops", "set", "dev.andromac", "MANAGE_ONGOING_CALLS", allowed ? "allow" : "default"], on: phone) else { return false }
        // The phone answers with what holds now.
        return await Server.shared.send(["t": "call_audio"], to: phone.id)
    }

    /// Lets AndroMac on the phone turn Wireless debugging on when this Mac opens the phone's screen, or takes that back,
    /// at which Android restarts it there.
    func letTurnOnDebugging(_ allowed: Bool, on phone: AppState.DeviceState) async -> Bool {
        let done = await set(["pm", allowed ? "grant" : "revoke", "dev.andromac", "android.permission.WRITE_SECURE_SETTINGS"], on: phone)
        if phase(phone.id) == .offersSwitch {
            phases[phone.id] = done ? nil : .warning(String(localized: "The phone did not take this setting. You can try again in Settings, under Screen & control."))
        }
        _ = await Server.shared.send(["t": "system_control", "cmd": "report"], to: phone.id)
        return done
    }

    private func set(_ command: [String], on phone: AppState.DeviceState) async -> Bool {
        guard !phone.remote, let tools = await Tools.current() else { return false }
        await ensureServer(tools.adb)
        defer { releaseServer() }
        guard case .success(let serial) = await Self.resolve(host: phone.host, adb: tools.adb, asking: false),
              await isThisPhone(phone.id, serial: serial, adb: tools.adb) != .no else { return false }
        return await Self.run(tools.adb, ["-s", serial, "shell"] + command).status == 0
    }

    /// Why nothing goes over adb while the phone also takes connections in the open. adb accepts any certificate, so somebody
    /// in between can lead even an encrypted connection of this Mac to the open port, and is then let in as this Mac.
    static func unencrypted(shizuku: Bool) -> String {
        shizuku ? String(localized: "Shizuku keeps an unencrypted debugging connection open on your phone, and somebody on the same Wi-Fi could get in through it. Stop Shizuku for now. To use both, turn off TCP mode in Shizuku’s settings and restart the phone.")
            : String(localized: "An unencrypted debugging connection is open on your phone, and somebody on the same Wi-Fi could get in through it. Turn on Wireless debugging on the phone and try again, or use a USB cable.")
    }

    /// The connection is encrypted, but this phone's Android leaves somebody on the same Wi-Fi another way in.
    static func unpatched(_ deviceID: String) -> String? {
        guard Store.shared.device(id: deviceID)?.about?.letsStrangersIn == true else { return nil }
        return String(localized: "Your phone’s Android is missing a security update from May 2026. Without it, somebody on the same Wi-Fi could control the phone while Wireless debugging is on. Update the phone, or turn Wireless debugging off and use a USB cable.")
    }

    /// `closed`: the open connection is, and the encrypted one has not come back.
    enum Way { case open(Adb, String), unencrypted(shizuku: Bool), stranger, gone, closed }

    /// Android asks about the network again when Wireless debugging was allowed there only once.
    static var allowAgain: String {
        String(localized: "AndroMac closed the unencrypted debugging connection. If your phone now asks about wireless debugging, choose to always allow it on this network, then try again.")
    }

    /// The way to a phone that adb has `found`: a cable, or an encrypted connection with no open one beside it. An open one is
    /// closed first, as a restart of the phone would (`adb usb`). Only with Wireless debugging on, which is the way back to the
    /// phone, and under Shizuku only when the user says so: it stops together with adb, and in its TCP mode opens the port again
    /// at its next start. Turning that mode off does not close the port either, so the message asks for a restart of the phone.
    private func way(to deviceID: String, host: String?, found: String, adb: Adb, stopsShizuku: Bool, wanted: () -> Bool) async -> Way {
        let (serial, near) = await withoutWaiting(found, host: host, adb: adb)
        switch await isThisPhone(deviceID, serial: serial, adb: near) {
        case .yes: return .open(near, serial)
        case .no: return .stranger
        case .plain: break
        }
        let said = await Self.run(near, ["-s", serial, "shell", "settings get global adb_wifi_enabled; pidof shizuku_server"], timeout: .seconds(3)).out
        let lines = said.split(whereSeparator: \.isNewline)
        let shizuku = lines.count > 1
        guard lines.first == "1", !shizuku || stopsShizuku else { return .unencrypted(shizuku: shizuku) }
        guard wanted() else { return .gone }
        Journal.note("adb: closing the phone's unencrypted connection")
        // adb on the phone may restart before it answers, so only asking the phone again says whether it worked. The
        // encrypted connection is back about three seconds later.
        _ = await Self.run(near, ["-s", serial, "usb"], timeout: .seconds(5))
        var way = Way.closed
        let start = ContinuousClock.now
        while start.duration(to: .now) < .seconds(12), wanted() {
            try? await Task.sleep(for: .seconds(1))
            guard case .success(let found) = await Self.resolve(host: host, adb: adb, asking: false) else { way = .closed; continue }
            let (serial, near) = await withoutWaiting(found, host: host, adb: adb)
            switch await isThisPhone(deviceID, serial: serial, adb: near) {
            case .yes:
                // The windows that were open went with the old connection.
                Task { await resume(deviceID) }
                return .open(near, serial)
            case .no: way = .stranger
            case .plain: way = .unencrypted(shizuku: shizuku)      // one that watches over itself is back at once
            }
        }
        return way
    }

    /// For a call's sound (`CallVoice`), which says when it no longer needs it.
    func callLine(to phone: AppState.DeviceState, stopsShizuku: Bool, wanted: () -> Bool) async -> Way {
        guard !phone.remote, let adb = await Tools.current()?.adb else { return .gone }
        await ensureServer(adb, for: phone.host)
        guard case .success(let found) = await Self.resolve(host: phone.host, adb: adb) else { return .gone }
        return await way(to: phone.id, host: phone.host, found: found, adb: adb, stopsShizuku: stopsShizuku, wanted: wanted)
    }

    func callLineClosed() { releaseServer() }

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
            if quality.mbps < min(chosen, 16), notes[deviceID] == nil, slowSaid.insert(deviceID).inserted {
                let slow = Phase.note(Self.slowNote(phone: slowBand.contains(deviceID)))
                if geometry.isEmpty { notes[deviceID] = slow } else { phases[deviceID] = slow }
            }
        }
        // The phone's panel is off already, and closing this window must not turn it on.
        if dark[deviceID] != nil { quality.screenOff = false }
        // Every window would play all of the phone's sound, one over the other.
        if sessions.values.contains(where: { $0.deviceID == deviceID }) { quality.audio = false }
        var started = session
        started.hears = session.sound ? session.source == "mic" : quality.audio && quality.source == "mic"
        var args = ["--serial=\(session.serial)"]
        if session.sound {
            quality.source = session.source
            args += quality.soundArguments
        } else {
            args.append("--window-title=\(session.title)")
            args += geometry
            args += quality.arguments(displayPixels: Self.displayPixels,
                                      capabilities: capabilities[deviceID] ?? .init(display: "", codecs: []),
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
            sessions[key] = started
            tellPhone(deviceID)
            processes[key] = process
            launching[deviceID] = key
            keepUp(key, process, mbps: quality.mbps)
            Task { await PhoneWallpaper.shared.refresh(deviceID, reached: true) }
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

    /// Why the picture is not at its best, naming the device to move when it is on 2.4 GHz.
    private static func slowNote(phone: Bool) -> String {
        let mac = CWWiFiClient.shared().interface()?.wlanChannel()?.channelBand == .band2GHz
        guard mac || phone else {
            return String(localized: "Your Wi-Fi is slow right now, so the picture has a lower quality. A 5 GHz network or a USB cable makes it sharp and smooth.")
        }
        let who = !phone ? String(localized: "this Mac", comment: "Switch … to a 5 GHz network")
            : !mac ? String(localized: "the phone", comment: "Switch … to a 5 GHz network")
            : String(localized: "this Mac and the phone", comment: "Switch … to a 5 GHz network")
        return String(localized: "2.4 GHz Wi-Fi is too slow for a sharp picture. Switch \(who) to a 5 GHz network, or use a USB cable.")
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

    /// The phone sends far ahead (`withoutWaiting`), so once the Wi-Fi carries less than it did, the picture
    /// comes later and later. The answer to a command waits in the same line: late twice in a row, the
    /// window opens again in its place with half the data.
    /// shortcut: an app's window would lose what is open in it, so it keeps its quality until it is opened again.
    private func keepUp(_ key: String, _ process: Process, mbps: Int) {
        guard let session = sessions[key], session.app == nil, !session.sound, AdbOutput.isWireless(session.serial) else { return }
        let less = Double(mbps) / 2 / Scrcpy.Quality.share
        guard quality.fitted(to: less, displayPixels: Self.displayPixels).mbps < mbps else { return }
        Task {
            var late = 0
            while late < 2 {
                try? await Task.sleep(for: .seconds(late == 0 ? 3 : 0.2))
                guard processes[key] === process else { return }
                let asked = ContinuousClock.now
                let answered = await Self.run(session.tools.adb, ["-s", session.serial, "shell", ":"], timeout: .seconds(4)).status == 0
                // No answer at all is a phone that left (`linkLost`), and a smaller picture does not bring it back.
                late = answered && asked.duration(to: .now) > .milliseconds(700) ? late + 1 : 0
            }
            guard processes[key] === process, restarts[key] == nil else { return }
            links[session.deviceID] = less
            restarts[key] = Self.geometry(pid: process.processIdentifier)
            Self.close(process)
        }
    }

    private func launched(_ key: String) {
        guard let deviceID = launching.first(where: { $0.value == key })?.key else { return }
        launching[deviceID] = nil
        if phase(deviceID) == .starting { phases[deviceID] = notes.removeValue(forKey: deviceID) }
        // Only a start that failed opens the window; what ends hours later must not take the keyboard.
        if processes[key] != nil { requests[deviceID]?.fromMenu = false }
    }

    /// 0 is the window being closed, 2 the phone going away mid-session; neither is worth a message.
    private func finished(_ key: String, status: Int32, reason: Process.TerminationReason, error: String?) {
        processes[key] = nil
        launched(key)
        let place = places.removeValue(forKey: key)
        guard let session = sessions[key] else { return }
        // 2 is the phone going away.
        if status == 2, AdbOutput.isWireless(session.serial) { forget(key, session, place: place ?? []) }
        sessions[key] = nil
        // scrcpy waits two seconds before it ends; the phone may have come back within them.
        if status == 2, let at = back[session.deviceID], at.timeIntervalSinceNow > -10 { Task { await resume(session.deviceID) } }
        if let geometry = restarts.removeValue(forKey: key) {
            let deviceID = session.deviceID
            let before = stops[deviceID]
            phases[deviceID] = .starting
            Task {
                // The address may be somebody else's by now.
                let trust = await isThisPhone(deviceID, serial: session.serial, adb: session.tools.adb)
                guard trust == .yes, stops[deviceID] == before else {
                    if stops[deviceID] == before { phases[deviceID] = trust == .plain ? .failed(Self.unencrypted(shizuku: false)) : Self.notSure }
                    settle(deviceID)
                    return tellPhone(deviceID)
                }
                launch(session, geometry: geometry)
            }
            return
        }
        if phase(session.deviceID).isNote, !sessions.values.contains(where: { $0.deviceID == session.deviceID }) {
            phases[session.deviceID] = nil
        }
        if status != 0, status != 2, reason != .uncaughtSignal, !phase(session.deviceID).busy {
            phases[session.deviceID] = .failed(error ?? String(localized: "The connection to the phone’s screen was lost. Check that both are on the same Wi-Fi, then open it again."))
        }
        settle(session.deviceID)
        tellPhone(session.deviceID)
    }

    /// What each phone was last told is open here.
    private var told = [String: String]()

    /// The phone says so in a notification of its own, whose Stop comes back as `stopAll(of:)`.
    private func tellPhone(_ deviceID: String) {
        let open = sessions.values.filter { $0.deviceID == deviceID }
        let shows = open.isEmpty ? "" : open.contains { $0.hears } ? "mic" : open.contains { $0.app == nil && !$0.sound } ? "screen"
            : open.contains { $0.app != nil } ? "app" : "sound"
        guard shows != told[deviceID, default: ""] else { return }
        told[deviceID] = shows
        Task { await Server.shared.send(["t": "mirror", "shows": shows], to: deviceID) }
    }

    /// A new session: the phone took its notice down when the last one ended.
    func reconnected(_ deviceID: String) {
        told[deviceID] = nil
        back[deviceID] = Date()
        // First which of the windows are still alive: the phone would show a notice for one that is about to close.
        Task {
            await resume(deviceID)
            tellPhone(deviceID)
            settle(deviceID)
        }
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
    nonisolated static func resolve(host: String?, adb: Adb, asking: Bool = true) async -> Result<String, Problem> {
        var devices = AdbOutput.devices(await run(adb, ["devices"], timeout: .seconds(4)).out)
        let services = await self.services(adb: adb)

        let cabled = devices.filter { $0.state == "device" }
        if let host {
            // A cable first: it carries far more than any Wi-Fi.
            for device in cabled where !AdbOutput.isWireless(device.serial) {
                let (_, out) = await run(adb, ["-s", device.serial, "shell", "ip", "-4", "-o", "addr"], timeout: .seconds(3))
                if out.contains("inet \(host)/") { return .success(device.serial) }
            }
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
            // Known by its name on the network while adb's list of names is empty, as it often is.
            for device in cabled where AdbOutput.isWireless(device.serial) {
                let (_, out) = await run(adb, ["-s", device.serial, "shell", "ip", "-4", "-o", "addr"], timeout: .seconds(3))
                if out.contains("inet \(host)/") { return .success(device.serial) }
            }
            guard asking else { return .failure(.debugging) }
            // `adb tcpip 5555`, the pre-Android 11 way, survives until the phone reboots.
            let (_, out) = await run(adb, ["connect", "\(host):5555"], timeout: .seconds(3))
            if out.contains("connected to") {
                devices = AdbOutput.devices(await run(adb, ["devices"]).out)
                if let serial = AdbOutput.ready(devices, at: host, services: services) { return .success(serial) }
            }
        }

        // Only when the phone's address is unknown. With a known address that matched nothing,
        // the one device adb does have is some other phone, and mirroring it under this phone's
        // name would hand the user control of the wrong device.
        if host == nil, cabled.count == 1 { return .success(cabled[0].serial) }
        if devices.contains(where: { $0.state == "unauthorized" }) { return .failure(.approval) }
        return .failure(.debugging)
    }

    nonisolated static func services(adb: Adb) async -> [AdbOutput.Service] {
        AdbOutput.services(await run(adb, ["mdns", "services"], timeout: .seconds(4)).out)
    }

    /// Runs an adb command and returns its combined output. A command that hangs, which `connect`
    /// to a silent address can, is killed after `timeout`.
    ///
    /// The output goes to a temporary file rather than a pipe: any adb command may fork the adb
    /// server, which inherits the descriptor and lives on, and a pipe read would then wait for
    /// the daemon forever. A file is simply read once the command itself has exited.
    nonisolated static func run(_ adb: Adb, _ args: [String], timeout: Duration = .seconds(15)) async -> (status: Int32, out: String) {
        await run(adb.url, args, timeout: timeout, environment: adb.environment)
    }

    nonisolated static func run(_ tool: URL, _ args: [String], timeout: Duration = .seconds(15),
                                environment: [String: String] = Tools.baseEnvironment) async -> (status: Int32, out: String) {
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
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = output
            process.standardError = output
            do { try process.run() } catch { return (-1, error.localizedDescription) }
            let kill = DispatchWorkItem { process.terminate() }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout.seconds, execute: kill)
            process.waitUntilExit()
            kill.cancel()
            let data = (try? Data(contentsOf: file)) ?? Data()
            return (process.terminationStatus, String(decoding: data, as: UTF8.self))
        }.value
    }

    /// What reaches this Mac from the phone in megabits a second, tried with one megabyte; nil when it does
    /// not arrive. No more than that: without `withoutWaiting` a phone sends far ahead, and all of it would
    /// still be on its way when the window opens.
    private nonisolated static func speed(adb: Adb, serial: String) async -> Double? {
        await Task.detached {
            let process = Process(), output = Pipe()
            process.executableURL = adb.url
            // Random, so that nothing on the way can squeeze it.
            process.arguments = ["-s", serial, "exec-out", "head -c 1000000 /dev/urandom"]
            process.environment = adb.environment
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            // What has come by then tells enough about a slow network.
            DispatchQueue.global().asyncAfter(deadline: .now() + 2.5) { process.terminate() }
            let handle = output.fileHandleForReading
            var arrived = [(at: Double, bytes: Int)]()
            var data = handle.availableData
            let start = ContinuousClock.now
            while !data.isEmpty {
                arrived.append((start.duration(to: .now).seconds, data.count))
                data = handle.availableData
            }
            return Scrcpy.megabits(arrived)
        }.value
    }

    // MARK: tools

    /// adb, and the server it talks to.
    struct Adb: Hashable {
        /// Beside adb's usual 5037.
        static let ownPort = 5137
        let url: URL
        /// Nil for the usual one.
        var port: Int?

        var environment: [String: String] {
            var env = Tools.baseEnvironment
            // Read by a server when it starts.
            env["ADB_BURST_MODE"] = "1"
            if let port {
                env["ANDROID_ADB_SERVER_PORT"] = String(port)
                // Cables, emulators and other phones belong to the usual server.
                env["ADB_USB"] = "0"
                env["ADB_EMU"] = "0"
                env["ADB_MDNS_AUTO_CONNECT"] = "0"
            }
            return env
        }
    }

    struct Tools {
        let scrcpy: URL
        let adb: Adb
        /// Set for the bundled copy; a Homebrew scrcpy knows where its own server and icon are.
        let server: URL?

        /// scrcpy takes the Dock icon, `scrcpy.png`, from a folder. Its own is next to its server;
        /// an app's window has the app's (`IconCache.dockIconFolder`).
        /// `hidden` for one without a window: it took a second AndroMac icon in the Dock.
        func environment(icon: URL? = nil, hidden: Bool = false) -> [String: String] {
            var env = adb.environment
            if hidden { env["SDL_MAC_BACKGROUND_APP"] = "1" }
            env["ADB"] = adb.url.path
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

        /// Away from the main thread: Google's signature on adb takes 50 ms to check.
        @concurrent static func current() async -> Tools? { find(downloaded: await ScrcpyUpdate.downloaded()) }

        private static let versions = OSAllocatedUnfairLock(initialState: [String: AdbOutput.Version]())

        private static func version(_ adb: URL) -> AdbOutput.Version? {
            let file = adb.resolvingSymlinksInPath()
            let changed = (try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date)?.timeIntervalSince1970
            let key = "\(file.path) \(changed ?? 0)"
            if let known = versions.withLock({ $0[key] }) { return known }
            let process = Process(), pipe = Pipe()
            process.executableURL = file
            process.arguments = ["version"]
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            let said = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            guard let found = AdbOutput.version(said) else { return nil }
            versions.withLock { $0[key] = found }
            return found
        }

        /// The newer adb, this Mac's (Homebrew, the Android SDK) or the one that comes with scrcpy. This Mac's
        /// when they speak different protocols: each would then end the other's server on port 5037, which would
        /// drop Android Studio's devices, or this mirror when Studio takes its server back.
        private static func newest(_ system: URL?, _ own: URL) -> URL {
            guard let system else { return own }
            guard let theirs = version(system), let ours = version(own), ours.isNewer(than: theirs) else { return system }
            return own
        }

        /// Prefer a verified update, then the bundle, then Homebrew.
        static func find(downloaded: URL? = nil) -> Tools? {
            let files = FileManager.default
            let home = files.homeDirectoryForCurrentUser.path
            let sdk = ProcessInfo.processInfo.environment["ANDROID_HOME"] ?? "\(home)/Library/Android/sdk"
            let first = { (paths: [String]) in
                paths.first { files.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
            }
            // Any program of this user can write to the SDK's folder, and adb carries what is typed on the phone.
            let systemAdb = ["/opt/homebrew/bin/adb", "/usr/local/bin/adb", "\(sdk)/platform-tools/adb"]
                .map(URL.init(fileURLWithPath:)).first { files.isExecutableFile(atPath: $0.path) && isGoogles($0) }
            if let downloaded {
                return Tools(scrcpy: downloaded.appendingPathComponent("scrcpy"),
                             adb: Adb(url: newest(systemAdb, downloaded.appendingPathComponent("adb"))),
                             server: downloaded.appendingPathComponent("scrcpy-server"))
            }
            if let scrcpy = Bundle.main.url(forAuxiliaryExecutable: "scrcpy"),
               let bundledAdb = Bundle.main.url(forAuxiliaryExecutable: "adb"),
               let server = Bundle.main.url(forResource: "scrcpy-server", withExtension: nil) {
                return Tools(scrcpy: scrcpy, adb: Adb(url: newest(systemAdb, bundledAdb)), server: server)
            }
            guard let scrcpy = first(["/opt/homebrew/bin/scrcpy", "/usr/local/bin/scrcpy"]),
                  let adb = systemAdb
            else { return nil }
            return Tools(scrcpy: scrcpy, adb: Adb(url: adb), server: nil)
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
