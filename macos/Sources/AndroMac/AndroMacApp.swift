// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import Combine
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
    @StateObject private var state = AppState.shared

    init() {
        // Before any state exists: a second copy must not touch the Keychain or the network.
        if !DemoMode.isOn && !SingleInstance.claim() { exit(0) }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuPanel().environmentObject(state).themed()
        } label: {
            MenuBarLabel().environmentObject(state)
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
            CommandGroup(after: .toolbar) {
                Divider()
                ForEach(Array(MainWindow.Tab.pages.enumerated()), id: \.element) { index, tab in
                    Button(tab.title, systemImage: tab.symbol) { state.showMainWindow(tab) }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                }
                Divider()
            }
            CommandMenu("Phone") { PhoneCommands().environmentObject(state) }
            CommandGroup(replacing: .help) {
                Link(destination: URL(string: "https://github.com/anilmetin0/AndroMac#readme")!) {
                    Label("AndroMac Help", systemImage: "questionmark.circle")
                }
                Link(destination: Release.repositoryURL) {
                    Label("AndroMac on GitHub", systemImage: "link")
                }
                Link(destination: URL(string: "https://github.com/anilmetin0/AndroMac/issues/new/choose")!) {
                    Label("Report a Problem", systemImage: "exclamationmark.bubble")
                }
            }
        }

    }

    static let mainWindowID = "main"
}

/// The panel's phone actions in the menu bar, for the phone the panel has open.
private struct PhoneCommands: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject private var mirror = ScreenMirror.shared

    var body: some View {
        let live = state.focusedDevice
        let id = live?.id ?? state.focusedDeviceID ?? Store.shared.pairedDevices.first?.id
        let caps = live?.caps ?? []
        Button("Ring this phone", systemImage: "bell.and.waves.left.and.right") {
            if let id { Task { await Server.shared.send(["t": "find_phone"], to: id) } }
        }
        .disabled(!caps.contains("find_phone"))
        Button("Open messages", systemImage: "message") { if let id { state.showMessages(for: id) } }
            .keyboardShortcut("m", modifiers: [.command, .shift])
            .disabled(!caps.contains("sms"))
        Button("Send files…", systemImage: "folder") { if let id { FileSending.choose(for: id) } }
            .keyboardShortcut("o", modifiers: .command)
            .disabled(!caps.contains("file"))
        Divider()
        if let live {
            let mirroring = mirror.isMirroring(live.id), sound = mirror.isPlayingSound(of: live.id)
            Button(mirroring ? "Stop mirroring" : "Mirror this phone's screen",
                   systemImage: mirroring ? "stop.circle" : "rectangle.on.rectangle") {
                mirror.toggle(deviceID: live.id, host: live.host, title: live.name)
            }
            .disabled(mirror.phase(live.id).busy)
            Button(sound ? "Stop the phone’s sound" : "Play the phone’s sound here",
                   systemImage: sound ? "speaker.slash" : "hifispeaker") {
                mirror.toggleSound(of: live.id, host: live.host, title: live.name)
            }
            .disabled(mirror.phase(live.id).busy || (mirroring && !sound))
            Divider()
            Button("Disconnect", systemImage: "xmark.circle") { Task { await Server.shared.hangUp(live.id) } }
                .disabled(!caps.contains("disconnect"))
        } else {
            Button("Connect", systemImage: "arrow.clockwise") {
                if let id { Task { await Server.shared.setAutoConnect(true, for: id) } }
            }
            .disabled(id == nil)
        }
    }
}

/// The menu bar icon, plus the battery percentage when asked for.
///
/// Also the one view that is always on screen, which makes it the place to hand the scene's
/// `openWindow` to AppKit: the right-click menu on the status item has no SwiftUI environment.
private struct MenuBarLabel: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.openWindow) private var openWindow
    /// How full the phone in the icon is.
    @State private var fill = 0

    var body: some View {
        HStack(spacing: 3) {
            Image(nsImage: state.menuBarState == .off ? MenuBarIcon.off : MenuBarIcon.phone[fill])
            if let battery = state.battery, state.showBatteryInMenuBar {
                Text("\(battery.level)")
                    .font(.system(size: 11).monospacedDigit())
                // The bolt macOS puts on its own battery while it charges.
                if battery.charging {
                    Image(systemName: "bolt.fill").font(.system(size: 8, weight: .semibold))
                }
            }
        }
        // The icon on its own said nothing under VoiceOver.
        .accessibilityLabel("AndroMac: " + state.headline)
        .onAppear {
            state.openMainWindow = { openWindow(id: AndroMacApp.mainWindowID) }
        }
        .task(id: state.menuBarState) { await move(to: state.menuBarState) }
    }

    /// The phone fills up when it connects and empties when it goes. While it charges it fills up
    /// again every few seconds: every picture costs the menu bar a redraw, so there are few of them,
    /// and none with the display asleep, in Low Power Mode or with Reduce Motion on.
    private func move(to new: MenuBarIcon.State) async {
        await run(to: new == .connected || new == .charging ? MenuBarIcon.full : 0, step: .milliseconds(70))
        while new == .charging, (try? await Task.sleep(for: .seconds(6), tolerance: .seconds(1))) != nil {
            guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, !ProcessInfo.processInfo.isLowPowerModeEnabled,
                  CGDisplayIsAsleep(CGMainDisplayID()) == 0 else { continue }
            fill = 0
            await run(to: MenuBarIcon.full, step: .milliseconds(220))
        }
    }

    private func run(to end: Int, step: Duration) async {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { fill = end; return }
        while fill != end, (try? await Task.sleep(for: step)) != nil { fill += fill < end ? 1 : -1 }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {

    private var cancellables = Set<AnyCancellable>()
    private var alertOpen = false
    /// A new request arriving while the alert is open must not be dropped: the newest one is kept
    /// and shown once the alert closes.
    private var queuedPairing: AppState.PairingRequest?

    func applicationDidFinishLaunching(_ notification: Notification) {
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

        Task { await Server.shared.start() }
        ShareExtension.enable()
        BluetoothCalls.shared.bootstrap()
        MeetingQuiet.shared.refresh()
        // Every launch offers what it finds — once per release, and never for one that was skipped.
        Task { await UpdateCheck.shared.checkAtLaunch() }
        UpdateCheck.shared.keepChecking()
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
        let click = NSClickGestureRecognizer(target: self, action: #selector(showStatusMenu(_:)))
        click.buttonMask = 0x2
        button.addGestureRecognizer(click)
        let drop = FileDropView(frame: button.bounds)
        drop.autoresizingMask = [.width, .height]
        button.addSubview(drop)
    }

    @MainActor
    private static func statusBarButton(in view: NSView) -> NSStatusBarButton? {
        if let button = view as? NSStatusBarButton { return button }
        for sub in view.subviews { if let found = statusBarButton(in: sub) { return found } }
        return nil
    }

    @MainActor @objc private func showStatusMenu(_ gesture: NSClickGestureRecognizer) {
        guard let view = gesture.view else { return }
        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "Open AndroMac"), action: #selector(openMain), keyEquivalent: "")
            .showSymbol("macwindow")
        menu.addItem(withTitle: String(localized: "Settings…"), action: #selector(openSettings), keyEquivalent: ",")
            .showSymbol("gearshape")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Quit AndroMac"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
            .showSymbol("power")
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.maxY + 4), in: view)
    }

    @MainActor @objc private func openMain() { openMainWindow(tab: .notifications) }
    @MainActor @objc private func openSettings() { AppState.shared.showSettings() }

    @MainActor
    private func openMainWindow(tab: MainWindow.Tab) { AppState.shared.showMainWindow(tab) }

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

    func applicationWillTerminate(_ notification: Notification) {
        BluetoothCalls.shared.disconnect()
        NotificationHistory.shared.flush()
        ClipboardHistory.shared.flush()
        PhoneWidget.quit()
        let ringers = MeetingQuiet.shared.handBack()
        // Closing the sessions politely, but never at the cost of a slow quit. Detached: this
        // method runs on the main actor, so a plain `Task` inherited it and could not even start
        // while this thread sat on the semaphore. Every quit waited out the whole timeout.
        // Cancelling a socket is quick; 200 ms is a ceiling, not a wait.
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            await Server.shared.giveBackRingers(ringers)
            await Server.shared.stop(updateUI: false)
            done.signal()
        }
        _ = done.wait(timeout: .now() + .milliseconds(200))
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        FileSending.share(urls.filter(\.isFileURL))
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
                    PairedDevice(key: request.peerKey, name: request.peerName)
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
