// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import Combine
import Foundation
import Observation
import SwiftUI

/// The single state object the menu bar UI reads from.
@MainActor
final class AppState: ObservableObject {

    static let shared = AppState()

    struct PairingRequest: Equatable {
        let peerKey: Data
        let peerName: String
        let sas: String
        /// Nothing is paired yet, so this is setup rather than an addition. Only wording depends on
        /// it — the SAS comparison is the same either way.
        let isFirstDevice: Bool
        /// The phone's LAN IPv4, so with two phones around the user can tell which one is asking.
        let address: String?

        /// The short fingerprint of the key being offered, so the user has something stable to
        /// recognise the device by later in Settings.
        var fingerprint: String { PairedDevice.fingerprint(of: peerKey) }
    }

    struct Battery: Equatable {
        var level: Int
        var charging: Bool
        var status: String
        var temperature: Double?
        /// Minutes until full while it charges, until empty otherwise; nil without an estimate.
        var minutesLeft: Int?
        /// Charge cycles so far, where the phone tells (Android 14).
        var cycles: Int?

        /// The phone's own, or while it is away what it had last. Nil with the battery not shared.
        static func shown(_ device: PairedDevice, _ live: DeviceState?, now: Date = Date()) -> Battery? {
            guard Store.shared.syncBattery else { return nil }
            if let live { return live.battery }
            return device.lastBattery.map {
                Battery(level: $0.level, charging: $0.charging, status: $0.charging ? "charging" : "discharging", minutesLeft: $0.minutesLeft(at: now))
            }
        }
    }

    /// The track playing on the phone.
    struct Media: Equatable {
        var playing: Bool
        var title: String
        var artist: String
        var app: String
        var pkg: String
        var progress: Progress? = nil
        /// The track's cover, re-encoded; it comes once per track and stays until the track changes.
        var art: Data? = nil
        /// The player's own buttons (shuffle, like), as the phone lists them.
        var actions: [Action] = []
        /// Set while a Play or Pause pressed here waits for the phone's word.
        var asked: Date? = nil

        struct Action: Equatable, Identifiable {
            let id: String
            let name: String
            /// A PNG drawn by the player, shown as a template so it takes the card's colour.
            let icon: Data?
        }

        /// Where the track is. The phone says so once and again only after a jump; in between this
        /// Mac counts on its own, so nothing is sent per second (PROTOCOL §6.10).
        struct Progress: Equatable {
            var position: TimeInterval
            var duration: TimeInterval
            var speed: Double
            var seekable: Bool
            var at = Date()

            init(position: TimeInterval, duration: TimeInterval, speed: Double = 1, seekable: Bool = true) {
                (self.position, self.duration, self.speed, self.seekable) = (position, duration, speed, seekable)
            }

            init?(_ message: [String: Any]) {
                guard let position = message["position"] as? Double, let duration = message["duration"] as? Double,
                      (1000...360_000_000).contains(duration), position >= 0 else { return nil }
                let speed = message["speed"] as? Double ?? 1
                self.init(position: min(position, duration) / 1000, duration: duration / 1000,
                          speed: (0...10).contains(speed) ? speed : 1, seekable: message["seek"] as? Bool ?? false)
            }

            func position(playing: Bool, now: Date) -> TimeInterval {
                playing ? min(duration, position + max(0, now.timeIntervalSince(at)) * speed) : position
            }
        }

        func sameTrack(_ other: Media?) -> Bool {
            other.map { $0.title == title && $0.artist == artist && $0.pkg == pkg } ?? false
        }
    }

    /// The phone's ringer and volume, and whether the Mac may change them.
    ///
    /// Silencing a phone needs Do Not Disturb access on Android, which is a separate grant from the
    /// notification access AndroMac already asks for. `canSilence` says whether that grant is in
    /// place, so the Mac can disable the control instead of sending a command the phone must refuse.
    struct PhoneSystem: Equatable {
        var ringer: String              // "normal" | "vibrate" | "silent"
        var volume: Int
        var volumeMax: Int
        var canSilence: Bool
        /// Wireless debugging is on, so screen mirroring can reach the phone without a cable.
        var wirelessDebugging: Bool = false
        /// Ring, notification and alarm volume, by wire name; empty from a phone that sends none.
        var streams: [String: Level] = [:]
        /// When the phone was last unlocked, to the hour; nil from a phone that does not say.
        var unlocked: Date?
        /// Do Not Disturb is on; nil from a phone that does not say.
        var dnd: Bool?
        /// The next alarm set on the phone, however far ahead (`NextAlarm`).
        var nextAlarm: Date?
        /// Android's number for the home screen picture; nil from a phone that does not say.
        var wallpaper: Int?
        /// Whether AndroMac there may turn Wireless debugging on by itself; nil where that cannot be or is not needed.
        var debuggingSwitch: Bool?

        struct Level: Equatable {
            var value: Int
            var max: Int
        }
    }

    enum Status: Equatable {
        case stopped
        case listening
        case connected(String)
        case failed(String)

        /// The listener is up, whether or not a phone is on the other end. Distinguishes "no phone
        /// right now" from "we are not even listening", which `refocus` must not confuse.
        var isLive: Bool {
            switch self {
            case .connected, .listening: return true
            case .stopped, .failed: return false
            }
        }
    }

    // Only the card reading this phone's controls should refresh on sound or playback changes.
    @MainActor @Observable final class Controls: Equatable {
        var system: PhoneSystem? { didSet { note() } }
        var media: Media? { didSet { note() } }
        /// Neither is there. Read by the panel, which a volume step must not draw again.
        private(set) var bare = true
        private func note() {
            let now = system == nil && media == nil
            if now != bare { bare = now }
        }
        nonisolated init() {}
        nonisolated static func == (lhs: Controls, rhs: Controls) -> Bool { lhs === rhs }
    }

    /// What one connected phone is reporting right now.
    ///
    /// Everything the Mac learns about a phone hangs off its session, so when the Mac holds several
    /// sessions there has to be one of these per phone. `id` is the device fingerprint, which is
    /// also the key `Store` files the pairing under.
    struct DeviceState: Equatable, Identifiable {
        let id: String
        var name: String
        var battery: Battery?
        var caps: Set<String> = []
        /// The AndroMac version the phone runs, from its hello; nil from a phone too old to say.
        var appVersion: AppVersion?
        /// Google Play updates that phone's copy, in its own time.
        var fromPlay = false
        var lastClipboard: String = ""
        /// Nil from a phone that cannot hand its calls over: Android 11 and older, or an older AndroMac.
        var callSound: CallSound?
        let controls = Controls()
        /// The IPv4 address the session came from. Screen mirroring finds the phone in adb by it.
        var host: String?
        /// Connected from another network (`RemoteAccess`): adb cannot reach it, and any phone adb does
        /// have here is a different one.
        var remote = false
    }

    /// The phones with a live session, in the order they connected.
    ///
    /// Paired-but-offline devices are NOT here — they live in `Store.pairedDevices`. That is the
    /// same split KDE Connect makes and for the same reason: trust is on disk and outlives any
    /// connection, reachability is a property of the moment. The panel joins the two lists.
    @Published var macEndpoints: [String] = []
    @Published var devices: [DeviceState] = []

    /// The device the single-peer parts of the UI are talking about: the most recent one to connect.
    @Published var focusedDeviceID: String?

    var focusedDevice: DeviceState? {
        // A paired phone picked while it is away stays the focused one: falling back to another
        // would send a file dropped on this phone's card to the wrong device.
        if let id = focusedDeviceID, Store.shared.device(id: id) != nil { return devices.first { $0.id == id } }
        return devices.first { $0.id == focusedDeviceID } ?? devices.last
    }

    @Published var status: Status = .stopped
    @Published var battery: Battery?
    @Published var pairing: PairingRequest?
    @Published var lastClipboard: String = ""
    /// Bumped by `Store` whenever the paired-device list changes on disk (renames, pause, clipboard
    /// target, unpair). The device rows read the list straight from `Store`, so this is what tells
    /// SwiftUI that the copy on screen is stale.
    @Published var pairedDevicesChanged = 0
    /// The macOS notification grant. Nil until `NotificationMirror` has asked the system.
    @Published var notificationsAuthorized: Bool? = nil

    /// Copy the focused device's readings into the single-peer fields above.
    ///
    /// Those fields are what the menu bar label, the status line and the clipboard line still read from.
    /// Rather than rewrite every one of them at once, the multi-device state is authoritative and
    /// this mirrors the focused device into them, so both descriptions stay true at the same time.
    ///
    /// Compare before assigning. Passing a published property as inout writes it back even
    /// when the helper leaves it unchanged, notifying every observer of this state.
    func refocus() {
        let device = focusedDevice
        let clipboard = device?.lastClipboard ?? ""
        let nextStatus = (device ?? devices.last).map { Status.connected($0.name) } ?? (status.isLive ? .listening : status)
        if battery != device?.battery { battery = device?.battery }
        if lastClipboard != clipboard { lastClipboard = clipboard }
        if status != nextStatus { status = nextStatus }
    }

    /// macOS keeps this Mac from being found: it asks for Local Network to announce a service, not to listen.
    @Published var unseen = false

    /// The listener's own state. Phones already connected do not need it, so with one here the
    /// menu bar keeps saying so.
    func listener(_ next: Status) {
        if devices.isEmpty { status = next } else { refocus() }
    }

    /// The phone that lost the focus by dropping off, and the one shown since.
    private var standIn: (dropped: String, shown: String)?

    /// A phone connected. It takes the focus only when no connected phone has it: another one
    /// joining the Wi-Fi took the panel, the Messages page and the next dropped file away from the
    /// one in use. One back from a short drop gets it back, unless another was picked meanwhile.
    func connected(_ id: String, name: String, host: String?, remote: Bool) {
        connecting.remove(id)
        let back = standIn.map { $0.dropped == id && $0.shown == focusedDeviceID } ?? false
        if back || !devices.contains(where: { $0.id == focusedDeviceID }) { focusedDeviceID = id; standIn = nil }
        update(deviceID: id, name: name) { $0.host = host; $0.remote = remote }
    }

    /// Update one device's state, creating its entry if this is its first message.
    func media(_ command: String, on deviceID: String, position: TimeInterval? = nil) {
        var message: [String: Any] = ["t": "media_control", "cmd": command]
        if let position { message["position"] = Int64(position * 1000) }
        nonisolated(unsafe) let out = message
        Task { await Server.shared.send(out, to: deviceID) }
    }

    /// Shown at once, as if the player were here; the phone's own word replaces it. A phone that says
    /// nothing did not do it.
    func setPlaying(_ playing: Bool, on deviceID: String) {
        media(playing ? "play" : "pause", on: deviceID)
        guard let media = devices.first(where: { $0.id == deviceID })?.controls.media, media.playing != playing else { return }
        show(on: deviceID) { $0.playing = playing }
    }

    /// Shown at once in the same way: until the phone answered, the Mac's own player jumped back.
    func seek(to position: TimeInterval, on deviceID: String) {
        media("seek", on: deviceID, position: position)
        show(on: deviceID) { $0.progress?.position = position }
    }

    private func show(on deviceID: String, _ change: (inout Media) -> Void) {
        guard let device = devices.first(where: { $0.id == deviceID }), let before = device.controls.media else { return }
        let now = Date()
        var media = before
        media.asked = now
        media.progress?.position = before.progress?.position(playing: before.playing, now: now) ?? 0
        media.progress?.at = now
        change(&media)
        update(deviceID: deviceID, name: device.name) { $0.controls.media = media }
        Task {
            try? await Task.sleep(for: .seconds(3))
            // `update` would bring back a phone that has left meanwhile.
            guard devices.contains(where: { $0.id == deviceID }) else { return }
            update(deviceID: deviceID, name: device.name) { if $0.controls.media?.asked == now { $0.controls.media = before } }
        }
    }

    /// The ringer mode, shown at once in the same way.
    func setRinger(_ mode: String, on deviceID: String) {
        PhoneControls.send("ringer", mode: mode, to: deviceID)
        guard let device = devices.first(where: { $0.id == deviceID }), let before = device.controls.system?.ringer, before != mode else { return }
        update(deviceID: deviceID, name: device.name) { $0.controls.system?.ringer = mode }
        ringerSet[deviceID]?.cancel()
        ringerSet[deviceID] = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            ringerSet[deviceID] = nil
            guard devices.contains(where: { $0.id == deviceID }) else { return }
            update(deviceID: deviceID, name: device.name) { $0.controls.system?.ringer = before }
        }
    }
    /// Until the phone says what its ringer is.
    private var ringerSet: [String: Task<Void, Never>] = [:]
    func heardRinger(from deviceID: String) { ringerSet.removeValue(forKey: deviceID)?.cancel() }

    /// Phones Connect was just clicked for. The Mac only knocks, so one that stays away says nothing.
    @Published private(set) var connecting: Set<String> = []

    func connect(_ deviceID: String) {
        guard connecting.insert(deviceID).inserted else { return }
        Task {
            await Server.shared.connect(deviceID)
            try? await Task.sleep(for: .seconds(10))
            connecting.remove(deviceID)
        }
    }

    /// Phones that ring because Ring was pressed here: a second `find_phone` stops them, so Ring turns into Stop.
    // shortcut: the phone does not report a ring it stopped itself (Found it, 30 s); Stop turns back
    // after the same 30 s, so a click within them can start a new ring.
    @Published private(set) var ringing: Set<String> = []
    private var ringEnds: [String: Task<Void, Never>] = [:]

    func ring(_ deviceID: String) { Task { await ring(deviceID) } }

    /// false when it did not reach the phone.
    @discardableResult
    func ring(_ deviceID: String) async -> Bool {
        guard await Server.shared.send(["t": "find_phone"], to: deviceID) else { return false }
        ringEnds.removeValue(forKey: deviceID)?.cancel()
        guard ringing.remove(deviceID) == nil else { return true }
        ringing.insert(deviceID)
        ringEnds[deviceID] = Task {
            try? await Task.sleep(for: .seconds(30))
            guard !Task.isCancelled else { return }
            ringing.remove(deviceID)
        }
        return true
    }

    /// A new song, or a play or pause, on a phone that is otherwise as it was. The player belongs to
    /// `Controls`, so that it redraws one card only, and `devices` says nothing about it.
    let mediaChanged = PassthroughSubject<[DeviceState], Never>()

    func update(deviceID: String, name: String, _ change: (inout DeviceState) -> Void) {
        if let index = devices.firstIndex(where: { $0.id == deviceID }) {
            // Changed in a copy: writing an element of a `@Published` array notifies even when it
            // comes out equal, and the menu bar label would redraw for every message.
            var device = devices[index]
            let media = device.controls.media
            change(&device)
            if device != devices[index] { devices[index] = device }
            else if device.controls.media != media { mediaChanged.send(devices) }
        } else {
            var fresh = DeviceState(id: deviceID, name: name)
            change(&fresh)
            devices.append(fresh)
        }
        if focusedDeviceID == nil { focusedDeviceID = deviceID }
        refocus()
    }

    /// The history and the copy each phone's panel shows first; the phones keep their own clipboards.
    func clearClipboard() {
        ClipboardHistory.shared.clear()
        for device in devices { update(deviceID: device.id, name: device.name) { $0.lastClipboard = "" } }
    }

    func removeDevice(id: String) {
        devices.removeAll { $0.id == id }
        if focusedDeviceID == id {
            focusedDeviceID = devices.last?.id
            standIn = focusedDeviceID.map { (id, $0) }
        }
        refocus()
    }

    /// The page the window shows. Picked in the sidebar it stands on its own: there is no way back from
    /// one list to another, only from a page that a link opened (`follow`).
    @Published var requestedTab: MainWindow.Tab = .notifications {
        didSet {
            guard requestedTab != oldValue else { return }
            // The window had grown for the settings beside the last page: a page without any goes back
            // to the width it had, instead of standing in the middle of the wider window.
            if pageSettingsShown, requestedTab.settings == nil {
                MainWindow.toggleSettings(self, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            }
            guard !travelling else { return }
            visitedBefore = []
            visitedAfter = []
        }
    }
    /// The pages the user came through to this one, and those they went back from.
    @Published private(set) var visitedBefore: [MainWindow.Tab] = []
    @Published private(set) var visitedAfter: [MainWindow.Tab] = []
    private var travelling = false

    /// A page's settings beside it are one step further in than the page.
    private var insideSettings: Bool { pageSettingsShown && requestedTab.settings != nil }
    var canGoBack: Bool { !visitedBefore.isEmpty || insideSettings }

    /// Opens a page from a link on the one that is showing.
    func follow(_ page: MainWindow.Tab) {
        guard page != requestedTab else { return }
        visitedBefore.append(requestedTab)
        visitedAfter = []
        travel(to: page)
    }

    func goBack() {
        if insideSettings { return MainWindow.toggleSettings(self, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) }
        guard let page = visitedBefore.popLast() else { return }
        visitedAfter.append(requestedTab)
        travel(to: page)
    }

    func goForward() {
        guard let page = visitedAfter.popLast() else { return }
        visitedBefore.append(requestedTab)
        travel(to: page)
    }

    private func travel(to page: MainWindow.Tab) {
        travelling = true
        requestedTab = page
        travelling = false
    }
    /// Whether a list shows its settings beside it (`MainWindow.Tab.settings`); the same switch for
    /// every list, as the inspector is in Finder.
    @Published var pageSettingsShown = false
    /// The page's width held while the window grows or shrinks around its settings, so the list
    /// stays put and only the settings column is revealed or covered. Nil the rest of the time.
    @Published var frozenListWidth: CGFloat?
    /// The scene's `openWindow` for the main window, handed over by the menu bar label so the
    /// AppKit side (the status item's right-click menu) can open it too.
    var openMainWindow: (() -> Void)?

    /// Settings, on the section last shown if the window was already there.
    func showSettings() {
        if case .setting = requestedTab { showMainWindow(requestedTab) } else { showMainWindow(.settings) }
    }

    /// Bring the main window up on `tab`. In an LSUIElement (accessory) app this does not work in a
    /// single call; the order matters: Dock policy first, then activation, then the window, then
    /// making it key. When the window closes, AppDelegate returns the policy to .accessory.
    func showMainWindow(_ tab: MainWindow.Tab) {
        // From the window itself it is a link; from the panel or a notification, a fresh start.
        if NSApp.keyWindow?.identifier?.rawValue.contains(AndroMacApp.mainWindowID) == true { follow(tab.page) } else {
            requestedTab = tab.page
            if case .appNotification = tab { visitedBefore = [.appNotifications] }
        }
        if tab.page != tab { pageSettingsShown = true }
        present(AndroMacApp.mainWindowID) { self.openMainWindow?() }
    }

    /// The Messages page on one phone: the page follows the focused phone (`Messages.follow`).
    /// The phone's own page, for this phone.
    func showPhone(_ deviceID: String) {
        focusedDeviceID = deviceID
        refocus()
        showMainWindow(.phone)
    }

    func showMessages(for deviceID: String) {
        focusedDeviceID = deviceID
        refocus()
        showMessages()
    }

    func showCalls(for deviceID: String) {
        focusedDeviceID = deviceID
        refocus()
        showMainWindow(.calls)
    }

    /// The main window's Messages page, on the phone the panel has open (`Messages.follow`).
    func showMessages() { showMainWindow(.messages) }

    /// Posted by everything that opens a window from the panel; the panel closes on it.
    static let closePanel = Notification.Name("AndroMac.closePanel")

    private func present(_ id: String, open: @escaping @MainActor () -> Void) {
        // Activate while the click that asked for the window is still being handled: since macOS
        // 14 activation is cooperative, and a request made 100 ms later, after the panel closed,
        // was refused, so the window opened behind the app in front.
        NSApp.setActivationPolicy(.regular)
        DockIcon.apply()
        NSApp.activate()
        NotificationCenter.default.post(name: Self.closePanel, object: nil)
        if let window = NSApp.windows.first(where: { $0.isVisible && $0.identifier?.rawValue.contains(id) == true }) {
            Self.bringForward(window)
            return
        }
        Task { @MainActor in
            await Task.yield()              // the panel goes first
            open()
            // A window made for the first time can take longer than a fixed wait: one that was not
            // there yet at 200 ms stayed behind the app in front.
            for _ in 0..<60 {
                try? await Task.sleep(for: .milliseconds(16))
                if let window = NSApp.windows.first(where: { $0.isVisible && $0.identifier?.rawValue.contains(id) == true }) {
                    Self.bringForward(window)
                    return
                }
            }
        }
    }

    /// ⌘Q: every window with a close button closes, which hands the Dock icon back (see
    /// `AppDelegate`). The menu bar panel stays, and so do the pairing and file prompts: they wait
    /// for an answer, and closed without one no phone could pair until a restart.
    static func closeAppWindows() {
        for window in NSApp.windows where window.isVisible && window.styleMask.isSuperset(of: [.titled, .closable]) {
            window.close()
        }
        if !appWindowVisible() { NSApp.setActivationPolicy(.accessory) }
    }

    /// Everything this Mac keeps about its phones goes with the last of them.
    static func forgetAllPhones() {
        let ids = Store.shared.pairedDevices.map(\.id)
        ids.forEach(forgetTraces)
        Store.shared.unpairAll()
        NotificationHistory.shared.clear()
        ClipboardHistory.shared.clear()
        FileHistory.shared.clear()
        AppModes.shared.clear()
        LiveActivities.shared.clear()
        IconCache.shared.clear()
        Task {
            // Beside it, not before it: the phones are cut off at once.
            async let cleared: Void = AppBanners.shared.clear()
            for id in ids { await Server.shared.hangUp(id, forgotten: true) }
            await Server.shared.stop()
            await cleared
            await Server.shared.start()
        }
    }

    /// One of several phones: its own notifications, queued files and mirror window go; the
    /// clipboard history is shared by all phones and stays.
    static func forget(_ id: String) {
        guard Store.shared.pairedDevices.count > 1 else { return forgetAllPhones() }
        forgetTraces(of: id)
        NotificationHistory.shared.forget(peer: id)
        Store.shared.unpair(id: id)
        // Told to stay away: it would dial again at once and ask to be paired.
        Task { await Server.shared.hangUp(id, forgotten: true) }
    }

    private static func forgetTraces(of id: String) {
        FileTransfer.shared.forget(id)
        ScreenMirror.shared.stopAll(of: id)
        Store.shared.phoneCodecs[id] = nil
        PhoneApps.shared.forget(id)
        PhoneWallpaper.shared.forget(id)
        LiveActivities.shared.sessionEnded(id)
    }

    /// Whether one of the app's own windows is still on screen, so closing another does not take
    /// the Dock icon away from it. The welcome window counts too: it asked for the Dock icon itself.
    /// Any window the user works in, which are the titled ones: the menu bar panel and the drop
    /// shelf are not.
    static func appWindowVisible(except closing: NSWindow? = nil) -> Bool {
        NSApp.windows.contains { $0 !== closing && $0.isVisible && $0.styleMask.contains(.titled) }
    }

    /// Puts a window up the way a regular app's comes up: Dock icon, ⌘-Tab, App Exposé and the
    /// menu bar, and the focus. An accessory app gets none of them, so a window opened while it
    /// still was one stayed behind and was missing from the three-finger swipe. Closing the last
    /// window hands them back (AppDelegate).
    static func bringForward(_ window: NSWindow) {
        NSApp.setActivationPolicy(.regular)
        DockIcon.apply()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // Activation is cooperative since macOS 14 and is refused once the click that asked for
        // the window has been handled: the window then opened behind the app in front. This puts
        // it on top either way.
        window.orderFrontRegardless()
    }
    /// A modal alert run from a Task holds up every other main-actor task until it is answered: no
    /// notification came in meanwhile. From the run loop it does not.
    static func outsideTask(_ body: @escaping @MainActor () -> Void) {
        RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated { body() } }
    }

    /// Published separately so the menu bar label is redrawn.
    @Published var showBatteryInMenuBar: Bool = Store.shared.showBatteryInMenuBar {
        didSet { Store.shared.showBatteryInMenuBar = showBatteryInMenuBar }
    }

    /// The panel's first line: what is going on.
    var headline: String {
        switch status {
        case .stopped:
            return Store.shared.isPaired
                ? String(localized: "Not connected") : String(localized: "Not paired")
        case .listening:
            return Store.shared.isPaired
                ? String(localized: "Waiting for phone") : String(localized: "Not paired")
        case .connected: return String(localized: "Connected")
        case .failed: return String(localized: "Can’t connect")
        }
    }

    /// The second line: which device, or why. Hidden when there is nothing to say.
    var subheadline: String? {
        if Store.shared.keychainDenied {
            return String(localized: "Keychain access denied. Restart the app and allow it.")
        }
        switch status {
        case .connected(let name): return AppState.displayName(name)
        case .failed(let message): return message
        case .listening, .stopped:
            return AppState.displayName(Store.shared.pairedDevices.first?.name ?? "")
        }
    }

    /// Android's `Build.MODEL` arrives raw: "sdk_gphone64_arm64", "SM_G991B", "Pixel_7".
    /// Showing a technical identifier in the panel answers no question and breaks the polished tone
    /// of the UI — so we turn it into a readable name. An empty name → nil (the row is hidden entirely).
    static func displayName(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return nil }

        let lower = name.lowercased()
        // Emulator identifiers: sdk_gphone64_arm64, sdk_gphone_x86, emulator64_arm64...
        if lower.contains("sdk_gphone") || lower.hasPrefix("emulator") || lower.contains("android_sdk") {
            return String(localized: "Android Emulator")
        }

        // Model names written with underscores or hyphens: "Pixel_7" → "Pixel 7".
        return name
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .split(separator: " ")
            .map(String.init)
            .joined(separator: " ")
    }

    /// The status dot. The silhouette already differentiates in the menu bar icon; this colour is an
    /// extra cue.
    var indicatorColor: Color {
        switch status {
        case .connected: return .green
        case .listening: return Store.shared.isPaired ? .orange : .secondary.opacity(0.5)
        case .failed: return .red
        case .stopped: return .secondary.opacity(0.5)
        }
    }

    var menuBarState: MenuBarIcon.State {
        switch status {
        case .connected: return battery.map { $0.charging && $0.level < 100 } == true ? .charging : .connected
        case .listening: return Store.shared.isPaired ? .waiting : .off
        case .stopped, .failed: return .off
        }
    }
}
