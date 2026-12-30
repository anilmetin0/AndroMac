// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import Combine
import Intents
import SwiftUI

@main
enum EntryPoint {
    @MainActor static func main() throws {
        // Bypass scene restoration, status items and the pairing window observer entirely.
        if DemoMode.isOn {
            let onscreen = ProcessInfo.processInfo.environment["ANDROMAC_DEMO_ONSCREEN"] == "1"
            NSApplication.shared.setActivationPolicy(onscreen ? .regular : .prohibited)
            try DemoMode.render()
        } else {
            AndroMacApp.main()
        }
    }
}

struct AndroMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    private let state = AppState.shared

    init() {
        // Before any state exists: a second copy must not touch the Keychain or the network.
        if !DemoMode.isOn && !SingleInstance.claim() { exit(0) }
        Store.takeOver()
        Store.handOver()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuPanel().environmentObject(state).themed()
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)

        // The full history lives in a separate window: the panel stays glanceable, while search and
        // long lists go here.
        Window("AndroMac", id: AndroMacApp.mainWindowID) {
            MainWindow().environmentObject(state).themed()
        }
        .defaultSize(width: 900, height: 720)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(after: .appInfo) {
#if !APPSTORE
                Button("Check for Updates…", systemImage: "arrow.down.circle") {
                    Task {
                        await UpdateCheck.shared.checkNow(manual: true)
                        // A release has its own window; "up to date" and an error show here.
                        if UpdateCheck.shared.available == nil || UpdateCheck.shared.lastError != nil { state.showMainWindow(.setting(.updates)) }
                    }
                }
#else
                Button("Check for Updates…", systemImage: "arrow.down.circle") { UpdateCheck.openAppStore() }
#endif
                Button("What’s New", systemImage: "sparkles") { WhatsNewWindow.show() }
            }
            // ⌘, goes to Settings inside the main window; this app has no separate Settings scene.
            CommandGroup(replacing: .appSettings) {
                Button("Settings…", systemImage: "gearshape") { state.showSettings() }
                    .keyboardShortcut(",", modifiers: .command)
            }
            // ⌘Q closes the windows like ⌘W, and AndroMac keeps running in the menu bar. Quitting is
            // in the menu bar icon: the panel's More menu or a right click. Logout, shutdown and
            // updates call `terminate` directly and are not affected.
            CommandGroup(replacing: .appTermination) {
                Button("Close AndroMac Windows", systemImage: "xmark.rectangle") { AppState.closeAppWindows() }
                    .keyboardShortcut("q", modifiers: .command)
            }
            SidebarCommands()
            CommandGroup(after: .toolbar) {
                ForEach(Array(MainWindow.Tab.pages.enumerated()), id: \.element) { index, tab in
                    Button(tab.title, systemImage: tab.symbol) {
                        state.requestedTab = tab
                        state.showMainWindow(tab)
                    }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                }
            }
            CommandMenu("Phone") { PhoneCommands().environmentObject(state) }
            CommandGroup(replacing: .help) {
                Link(destination: URL(string: "https://github.com/anilmetin0/AndroMac#readme")!) {
                    Label("AndroMac Help", systemImage: "questionmark.circle")
                }
                Link(destination: Release.repositoryURL) {
                    Label("AndroMac on GitHub", systemImage: "link")
                }
                Button("Report a Problem…", systemImage: "exclamationmark.bubble") { ReportWindow.show() }
            }
        }

    }

    static let mainWindowID = "main"
}

/// The panel's phone actions in the menu bar, for the phone the panel has open.
private struct PhoneCommands: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var mirror = ScreenMirror.shared
    private let shared = SharedSettings.shared

    var body: some View {
        let live = state.focusedDevice
        let id = live?.id ?? state.focusedDeviceID ?? Store.shared.pairedDevices.first?.id
        let caps = live?.caps ?? []
        let ringing = id.map(state.ringing.contains) == true
        Button(ringing ? "Stop ringing" : "Ring this phone", systemImage: ringing ? "stop.circle" : "bell.and.waves.left.and.right") {
            if let id { state.ring(id) }
        }
        .disabled(!caps.contains("find_phone"))
        Button("Open messages", systemImage: "message") { if let id { state.showMessages(for: id) } }
            .keyboardShortcut("m", modifiers: [.command, .shift])
            .disabled(!caps.contains("sms"))
        Button("Open calls", systemImage: "phone") { if let id { state.showCalls(for: id) } }
            .keyboardShortcut("k", modifiers: [.command, .shift])
            .disabled(live == nil)
        Button("Send files…", systemImage: "folder") { if let id { FileSending.choose(for: id) } }
            .keyboardShortcut("o", modifiers: .command)
            .disabled(!caps.contains("file"))
        Button("Send my clipboard", systemImage: "doc.on.clipboard") {
            Task { await ClipboardWatcher.shared.sendCurrent() }
        }
        .keyboardShortcut("c", modifiers: [.command, .shift])
        .disabled(!caps.contains("clipboard") || !Store.shared.syncClipboard)
        if let live {
            Divider()
            if let media = live.controls.media {
                Menu("Music", systemImage: "music.note") {
                    Section(media.title) {
                        Button(media.playing ? "Pause" : "Play", systemImage: media.playing ? "pause.fill" : "play.fill") {
                            state.setPlaying(!media.playing, on: live.id)
                        }
                        Button("Next", systemImage: "forward.fill") { state.media("next", on: live.id) }
                        Button("Previous", systemImage: "backward.fill") { state.media("previous", on: live.id) }
                    }
                }
            }
            if let system = live.controls.system {
                Picker("Ringer", systemImage: "bell", selection: Binding(get: { system.ringer }, set: { state.setRinger($0, on: live.id) })) {
                    ForEach(PhoneControls.modes.filter { $0.mode != "silent" || system.canSilence }, id: \.mode) {
                        Label(String(localized: $0.label), systemImage: $0.symbol).tag($0.mode)
                    }
                }
                .pickerStyle(.menu)
            }
#if !APPSTORE
            let recent = PhoneApps.shared.recent(on: live.id)
            if !recent.isEmpty, !live.remote {
                Menu("Open App", systemImage: "square.grid.2x2") {
                    ForEach(recent) { app in Button(app.label) { PhoneApps.open(app, on: live, fromMenu: true) } }
                    Divider()
                    Button("All Apps") { state.showMainWindow(.apps) }
                }
            }
#endif
#if !APPSTORE
            Divider()
            let mirroring = mirror.isMirroring(live.id), sound = mirror.isPlayingSound(of: live.id)
            Button(mirroring ? "Stop mirroring" : "Mirror this phone’s screen",
                   systemImage: mirroring ? "stop.circle" : "rectangle.on.rectangle") {
                mirror.toggle(deviceID: live.id, host: live.host, title: live.name, fromMenu: true)
            }
            .disabled(mirror.phase(live.id).busy)
            Button(sound ? "Stop the phone’s sound" : "Play the phone’s sound here",
                   systemImage: sound ? "speaker.slash" : "hifispeaker") {
                mirror.toggleSound(of: live.id, host: live.host, title: live.name, fromMenu: true)
            }
            .disabled(mirror.phase(live.id).busy || (mirroring && !sound))
#endif
            Divider()
            Button("Disconnect", systemImage: "xmark.circle") { Task { await Server.shared.hangUp(live.id) } }
                .disabled(!caps.contains("disconnect"))
        } else {
            Divider()
            Button("Connect", systemImage: "arrow.clockwise") {
                if let id { state.connect(id) }
            }
            .disabled(id.map(state.connecting.contains) != false)
        }
        if Store.shared.sharesSettings {
            Toggle("Connect automatically", systemImage: "arrow.triangle.2.circlepath", isOn: shared.binding(.autoConnect))
        }
        Button("Phone Settings…", systemImage: "gearshape") { state.showMainWindow(.setting(.devices)) }
    }
}

/// The menu bar icon, plus the battery percentage when asked for.
///
/// Also the one view that is always on screen, which makes it the place to hand the scene's
/// `openWindow` to AppKit: the right-click menu on the status item has no SwiftUI environment.
private struct MenuBarLabel: View {
    @StateObject private var look = MenuBarLook()
    @Environment(\.openWindow) private var openWindow
    /// How full the phone in the icon is.
    @State private var fill = 0
    @State private var wasCharging = false
    /// Files on their way: how far, in steps of five so that the menu bar is redrawn seldom.
    @State private var transfer: String?
    @State private var transferSince: Date?
    @State private var deliveredBefore = 0

    /// Beside the icon: a file's progress, else the battery where the user asked for it.
    private var shown: String? {
        transfer ?? (look.shown.showsBattery ? look.shown.battery.map { String(localized: "\($0)%") } : nil)
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(nsImage: look.shown.icon == .off ? MenuBarIcon.off
                  : charging ? MenuBarIcon.charging[fill] : MenuBarIcon.phone[fill])
            // As the system's own battery reads, in the size of the clock beside it.
            if let shown { Text(shown).font(.system(size: 13, weight: .medium).monospacedDigit()) }
        }
        // The icon on its own said nothing under VoiceOver.
        .accessibilityLabel(["AndroMac: " + look.shown.headline, shown].compactMap(\.self).joined(separator: ", "))
        .onAppear {
            AppState.shared.openMainWindow = { openWindow(id: AndroMacApp.mainWindowID) }
        }
        .task(id: [charging ? 1 : 0, level]) { await move(to: level) }
        .onReceive(FileTransfer.shared.$progress) { follow($0) }
        .task(id: transfer == Self.arrived) {
            guard transfer == Self.arrived, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            transfer = nil
        }
    }

    private static let arrived = "✓"

    /// One that is over within a second does not show: it would only flicker.
    private func follow(_ progress: FileTransfer.Progress?) {
        // The rest of a batch waits for a phone that has left.
        guard let progress, !progress.waiting else {
            if transfer != nil { transfer = FileTransfer.shared.delivered > deliveredBefore ? Self.arrived : nil }
            transferSince = nil
            return
        }
        guard !progress.asking else { return }
        guard let since = transferSince else {
            transferSince = Date()
            deliveredBefore = FileTransfer.shared.delivered
            return
        }
        guard Date().timeIntervalSince(since) > 1 else { return }
        let next = (progress.outgoing ? "↑ " : "↓ ") + String(localized: "\(progress.percent / 5 * 5)%")
        if next != transfer { transfer = next }
    }

    private var charging: Bool { look.shown.icon == .charging }

    private var level: Int {
        look.shown.icon == .connected || charging ? MenuBarIcon.fill(for: look.shown.battery) : 0
    }

    /// The phone fills to its battery's level when it connects and empties when it goes. Plugged in,
    /// it fills up once and settles; the bolt then says the rest. Nothing repeats: each picture costs
    /// the menu bar a redraw, and something moving there all the time draws the eye.
    private func move(to level: Int) async {
        let pluggedIn = charging && !wasCharging && fill > 0
        wasCharging = charging
        if pluggedIn, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            if fill == MenuBarIcon.full { fill = 0 }
            await run(to: MenuBarIcon.full, seconds: 0.9)
            try? await Task.sleep(for: .milliseconds(350))
        }
        await run(to: level, seconds: 0.6)
    }

    private func run(to end: Int, seconds: Double) async {
        let count = abs(end - fill)
        guard count > 0, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { fill = end; return }
        // Eases in and out: each step comes when the level has got that far.
        func time(_ step: Int) -> Double { acos(1 - 2 * Double(step) / Double(count)) / .pi }
        for step in 1...count {
            guard (try? await Task.sleep(for: .seconds(seconds * (time(step) - time(step - 1))))) != nil else { return }
            fill += fill < end ? 1 : -1
        }
    }
}

/// What the menu bar shows of the state. macOS draws the icon again for every change its view hears of,
/// and most of what a phone sends does not show there.
@MainActor private final class MenuBarLook: ObservableObject {
    struct Shown: Equatable {
        var icon = MenuBarIcon.State.off, battery: Int?, showsBattery = false, headline = ""
    }

    @Published private(set) var shown = Shown()
    private var changes: AnyCancellable?

    init() {
        read()
        // Announced before the change, so read a moment later.
        changes = AppState.shared.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.read() }
        }
    }

    private func read() {
        let state = AppState.shared
        let now = Shown(icon: state.menuBarState, battery: state.battery?.level,
                        showsBattery: state.showBatteryInMenuBar, headline: state.headline)
        if now != shown { shown = now }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {

    private var cancellables = Set<AnyCancellable>()
    private var alertOpen = false
    /// A new request arriving while the alert is open must not be dropped: the newest one is kept
    /// and shown once the alert closes.
    private var queuedPairing: AppState.PairingRequest?

    /// macOS says that the Focus has changed.
    func application(_ application: NSApplication, handlerFor intent: INIntent) -> Any? {
        intent is INShareFocusStatusIntent ? DoNotDisturb.shared : nil
    }

    /// A right click on the Dock icon, which is there while a window is open.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let state = AppState.shared
        return state.focusedDevice.map { PanelMenu.forDock(MenuPanel.quickItems($0, state, calls: false)) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        closeWhenEnded()
        Journal.note("started, \(UpdateCheck.currentLabel) on macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        NSApp.setActivationPolicy(.accessory)      // do not appear in the Dock
        AppTheme.apply(UserDefaults.standard.string(forKey: AppTheme.appearanceKey) ?? "")
        // A window the system restores at launch comes up while the app is still an accessory, so
        // it is not key and its first click only activated the app: the sidebar seemed to ignore
        // it. Bring such a window forward properly once it is on screen.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            MainActor.assumeIsolated {
                guard let window = NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) }),
                      !window.isKeyWindow else { return }
                AppState.bringForward(window)
            }
        }
        // Launching AndroMac again, from any copy, opens the window of the one already running.
        DistributedNotificationCenter.default().addObserver(
            forName: SingleInstance.showRequest, object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { AppState.shared.showMainWindow(.notifications) } }
        NotificationMirror.shared.bootstrap()

        AppState.shared.$pairing
            .receive(on: RunLoop.main)
            .sink { [weak self] request in
                guard let request else { return }
                MainActor.assumeIsolated { self?.presentPairing(request) }
            }
            .store(in: &cancellables)

        // Hide the Dock icon again when the last app window closes — we are a menu bar app.
        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: nil, queue: .main
        ) { note in
            // The window is read here; the rest runs on the main actor (queue: .main), which the
            // compiler cannot see through the notification closure.
            let window = note.object as? NSWindow
            MainActor.assumeIsolated {
                // Any titled window: the update, pairing and file windows count as much as the
                // main one, and the last of them to close puts the app back in the menu bar only.
                guard let window, window.styleMask.contains(.titled), !DemoMode.isOn,
                      !AppState.appWindowVisible(except: window)
                else { return }
                NSApp.setActivationPolicy(.accessory)
            }
        }

        // The very first launch waits for the welcome window's page about them: macOS asks for
        // notifications and the local network the moment they are used.
        WhatsNewWindow.skipOnNewInstallation()
        if OnboardingWindow.isDue { SystemPermissions.shared.hold() } else { SystemPermissions.shared.goOnAir() }
#if !APPSTORE
        ShareExtension.enable()
#endif
        FileTransfer.shared.restore()
        BluetoothCalls.shared.bootstrap()
        MeetingQuiet.shared.refresh()
        DoNotDisturb.shared.refresh()
        StayAwake.apply()
        PhoneWidget.start()
        MacControl.shared.followPlayers()
#if !APPSTORE
        CodeTyper.followApps()
#endif
        LiveActivities.shared.followMusic()
        SystemPlayer.shared.start()
        // Every launch offers what it finds — once per release, and never for one that was skipped.
#if !APPSTORE
        Task { await UpdateCheck.shared.checkAtLaunch() }
        UpdateCheck.shared.keepChecking()
#endif
        // The status item exists once the scene is up, one runloop turn from now.
        DispatchQueue.main.async { self.installStatusItemMenu() }
        // The welcome window, on the very first launch only.
        DispatchQueue.main.async { OnboardingWindow.showOnFirstLaunch() }
    }

    // MARK: right-click on the menu bar icon

    /// `MenuBarExtra(.window)` has no secondary-click menu of its own, so one is attached to the
    /// status bar button it creates. Left click still opens the panel; right click shows this.
    @MainActor
    private func installStatusItemMenu() {
        guard let button = NSApp.windows
            .first(where: { String(describing: type(of: $0)).contains("StatusBarWindow") })?
            .contentView.flatMap(Self.statusBarButton) else { return }
        Self.statusButton = button
        let click = NSClickGestureRecognizer(target: self, action: #selector(showStatusMenu(_:)))
        click.buttonMask = 0x2
        button.addGestureRecognizer(click)
        let drop = FileDropView(frame: button.bounds)
        drop.autoresizingMask = [.width, .height]
        button.addSubview(drop)
    }

    /// The icon the panel belongs to; the live activity's capsule is a status item of its own.
    @MainActor static weak var statusButton: NSStatusBarButton?

    @MainActor
    private static func statusBarButton(in view: NSView) -> NSStatusBarButton? {
        if let button = view as? NSStatusBarButton { return button }
        for sub in view.subviews { if let found = statusBarButton(in: sub) { return found } }
        return nil
    }

    @MainActor @objc private func showStatusMenu(_ gesture: NSClickGestureRecognizer) {
        guard let view = gesture.view else { return }
        PanelMenu.show(MenuPanel.statusMenuItems(.shared), under: view)
    }


    /// Opening the same copy again from Finder or Spotlight: there is no Dock icon, so show the window.
    /// A click on one of our notifications arrives as a reopen too, in either order with the
    /// click itself: the window waits a moment, and stays shut if it was a notification click.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !flag else { return true }
        // The click's own handler can come well after the reopen (a received file then showed the
        // window over the Finder window it had opened), so watch for it for a while.
        let reopened = Date()
        Task { @MainActor in
            for _ in 0..<16 {
                try? await Task.sleep(for: .milliseconds(50))
                if NotificationMirror.lastClick > reopened.addingTimeInterval(-1) { return }
            }
            AppState.shared.showMainWindow(.notifications)
        }
        return true
    }

    /// `kill` and an installer end the app this way: closed properly, its phone windows go with it.
    private var ended: DispatchSourceSignal?
    private func closeWhenEnded() {
        signal(SIGTERM, SIG_IGN)
        ended = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        ended?.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        ended?.resume()
    }

    func applicationWillTerminate(_ notification: Notification) {
        BluetoothCalls.shared.disconnect()
        NotificationHistory.shared.flush()
        ClipboardHistory.shared.flush()
        FileHistory.shared.flush()
        FileTransfer.shared.flush()
        PictureHandle.discard()
        PhoneWidget.quit()
        let ringers = MeetingQuiet.shared.handBack(), quiet = DoNotDisturb.shared.handBack()
        // Closing the sessions politely, but never at the cost of a slow quit. Detached: this
        // method runs on the main actor, so a plain `Task` inherited it and could not even start
        // while this thread sat on the semaphore. Every quit waited out the whole timeout.
        // Cancelling a socket is quick; 200 ms is a ceiling, not a wait.
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            await Server.shared.giveBackRingers(ringers, disturb: quiet)
            await Server.shared.stop(updateUI: false)
            done.signal()
        }
        _ = done.wait(timeout: .now() + .milliseconds(200))
        // Now that closing the sessions has noted when each phone was last here.
        Store.shared.savePairedDevices()
        Store.handOver()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let page = urls.lazy.compactMap(PhoneSnapshot.Page.init(url:)).first {
            let tab: MainWindow.Tab = switch page {
            case .phone: .phone
            case .messages: .messages
            case .notifications: .notifications
            case .clipboard: .clipboard
            case .apps: .apps
            }
            AppState.shared.showMainWindow(tab)
        }
        for url in urls where url.scheme == "andromac" && url.host() == "banner" { NotificationMirror.shared.answered(url) }
        if let link = urls.first(where: { $0.scheme?.lowercased() == "tel" }) {
            BluetoothCalls.shared.linkedNumber = CallNumber.inLink(link)
            AppState.shared.pageSettingsShown = false      // in a small window they hide the keypad
            AppState.shared.showMainWindow(.calls)
        }
        let files = urls.filter(\.isFileURL)
        if !files.isEmpty { FileSending.share(files) }
    }

    /// Pairing is confirmed by the user; the code must match the one on the phone (PROTOCOL §3).
    @MainActor
    private func presentPairing(_ request: AppState.PairingRequest) {
        guard !alertOpen else { queuedPairing = request; return }
        alertOpen = true

        PairingWindow.show(request) { [weak self] approved in
            guard let self else { return }
            self.alertOpen = false

            if approved {
                // Added, not replaced: approving a phone must never quietly drop one already paired.
                Store.shared.remember(
                    PairedDevice(key: request.peerKey, name: request.peerName, lastAddress: request.address)
                )
            }
            Task { await Server.shared.rearm(key: request.peerKey, approved: approved) }

            let next = self.queuedPairing
            self.queuedPairing = nil
            // Queued while this one was open, so "first device" may no longer be true.
            if let next, next != request {
                self.presentPairing(.init(
                    peerKey: next.peerKey, peerName: next.peerName, sas: next.sas,
                    isFirstDevice: Store.shared.pairedDevices.isEmpty, address: next.address
                ))
            }
        }
    }
}
