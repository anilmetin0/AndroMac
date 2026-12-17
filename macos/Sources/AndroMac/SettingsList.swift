import AndroMacKit
import AppKit
import SwiftUI

// MARK: - Settings

struct SettingsList: View {

    @EnvironmentObject private var state: AppState
    @State private var showBatteryInMenuBar = Store.shared.showBatteryInMenuBar
    @State private var launchAtLogin = Store.shared.launchAtLogin
    @State private var launchError: String?
    @AppStorage("colorIcons") private var colorIcons = true
    @State private var lowBatteryAlert = Store.shared.lowBatteryAlert
    @State private var lowBatteryThreshold = Store.shared.lowBatteryThreshold
    @State private var notificationSound = Store.shared.notificationSound
    /// Picked in the main window's sidebar.
    let section: SettingsSection
    @State private var fileTransfer = Store.shared.fileTransfer
    @State private var fileAutoAccept = Store.shared.fileAutoAccept
    @State private var syncBattery = Store.shared.syncBattery
    @State private var syncClipboard = Store.shared.syncClipboard
    @State private var syncNotifications = Store.shared.syncNotifications
    @State private var syncMedia = Store.shared.syncMedia
    @State private var clipboardAutoSend = Store.shared.clipboardAutoSend
    @State private var clipboardSkipSensitive = Store.shared.clipboardSkipSensitive
    @State private var clipboardPull = Store.shared.clipboardPull
    @State private var language = SettingsList.selectedLanguage
    private let initialLanguage = SettingsList.selectedLanguage
    @ObservedObject private var updates = UpdateCheck.shared
    @ObservedObject private var updater = Updater.shared
    @State private var updateCheck = Store.shared.updateCheck
    @State private var updateAutoInstall = Store.shared.updateAutoInstall
    @State private var updateBeta = Store.shared.updateBeta
    @State private var mirrorAudio = Store.shared.mirrorAudio
    @State private var mirrorScreenOff = Store.shared.mirrorScreenOff
    @State private var mirrorStayAwake = Store.shared.mirrorStayAwake
    @State private var mirrorMaxSize = Store.shared.mirrorMaxSize
    @State private var confirmForgetAll = false
    @State private var confirmReset = false

    var body: some View {
        Form {
            if section == .notifications || section == .clipboard {
                Section {
                    SettingsHeader(section: section)
                        .listRowBackground(Color.clear)
                }
            }
            switch section {
            case .general: general
            case .devices: devices
            case .notifications: notifications
            case .clipboard: clipboard
            case .sharing:
                notifications
                clipboard
                files
            case .calls:
                BluetoothCallSettings()
                mirroring
            case .updates: updatesSection
            case .privacy:
                encryption
                permissions
            case .advanced: advanced
            }
        }
        .formStyle(.grouped)
        .softScrollEdges()
    }

    // MARK: sections

    // A section repeats no page title: the toolbar already names the page, as in System Settings.
    @ViewBuilder
    private var general: some View {
        Section {
            Toggle(isOn: $launchAtLogin) {
                SettingLabel(symbol: "power", title: String(localized: "Open at login"))
            }
            .onChange(of: launchAtLogin) { _, v in
                // Prevents a retry on the rollback pass (below we set the toggle back to
                // the system's real state).
                guard v != Store.shared.launchAtLogin else { return }
                if let error = Store.shared.setLaunchAtLogin(v) {
                    launchError = error.localizedDescription
                    launchAtLogin = Store.shared.launchAtLogin
                } else {
                    launchError = nil
                }
            }
            if let launchError {
                Text(launchError)
                    .font(Theme.Font.label)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Toggle(isOn: $showBatteryInMenuBar) {
                SettingLabel(symbol: "battery.75percent", title: String(localized: "Show battery percentage in the menu bar"))
            }
            .onChange(of: showBatteryInMenuBar) { _, v in
                state.showBatteryInMenuBar = v
            }

            Picker(selection: $language) {
                Text("System").tag("")
                // The .lproj folders in the bundle determine the list: adding a new translation
                // only means dropping in the file, no code changes here.
                ForEach(SettingsList.languages, id: \.self) { code in
                    Text(SettingsList.languageName(code)).tag(code)
                }
            } label: {
                SettingLabel(symbol: "globe", title: String(localized: "Language"),
                             detail: String(localized: "Applies after restarting AndroMac."))
            }
            .onChange(of: language) { _, code in
                // The language is read only at app launch; the change takes effect after a restart.
                // A demo shares the real preferences domain, so it changes nothing there.
                guard !DemoMode.isOn else { return }
                if code.isEmpty {
                    UserDefaults.standard.removeObject(forKey: "AppleLanguages")
                } else {
                    UserDefaults.standard.set([code], forKey: "AppleLanguages")
                }
            }
            if language != initialLanguage {
                Button("Restart") { SettingsList.relaunch() }
            }
        }

        // No header: the first row already says Appearance.
        Section {
            AppearancePicker()
            AccentPicker()
            Toggle(isOn: $colorIcons) {
                SettingLabel(symbol: "paintpalette", title: String(localized: "Colored icons"))
            }
        }
    }

    // These controls are also available beside their history lists.
    private var clipboard: some View {
        Section {
            Toggle(isOn: $syncClipboard) {
                SettingLabel(symbol: "doc.on.clipboard", title: String(localized: "Sync clipboard"))
            }
            .onChange(of: syncClipboard) { _, v in
                Store.shared.syncClipboard = v
                Task { await ClipboardWatcher.shared.refresh() }
            }
            Picker(selection: $clipboardAutoSend) {
                Text("Automatically, when I copy").tag(true)
                Text("Only when I ask").tag(false)
            } label: {
                SettingLabel(symbol: "paperplane", title: String(localized: "Send automatically"))
            }
            .disabled(!syncClipboard)
            .onChange(of: clipboardAutoSend) { _, v in
                Store.shared.clipboardAutoSend = v
                Task { await ClipboardWatcher.shared.refresh() }
            }

            Toggle(isOn: $clipboardSkipSensitive) {
                SettingLabel(symbol: "eye.slash", title: String(localized: "Never send a concealed clipboard"), detail: String(localized: "Keep copies marked as private on this Mac."))
            }
            .disabled(!syncClipboard)
            .onChange(of: clipboardSkipSensitive) { _, v in Store.shared.clipboardSkipSensitive = v }

            Toggle(isOn: $clipboardPull) {
                SettingLabel(symbol: "arrow.down.doc", title: String(localized: "Ask the phone for its clipboard when the panel opens"))
            }
            .disabled(!syncClipboard)
            .onChange(of: clipboardPull) { _, v in Store.shared.clipboardPull = v }
        } header: {
            if section == .sharing { Text("Clipboard") }
        } footer: {
            // Being straight about the asymmetry is better than a symmetric-looking setting that
            // silently does nothing in one direction.
            Text("Instant with \"Display over other apps\" allowed on the phone, otherwise the phone asks first.").formNote()
        }
    }

    private var notifications: some View {
        Section {
            Toggle(isOn: $syncNotifications) {
                SettingLabel(symbol: "bell", title: String(localized: "Mirror notifications"))
            }
            .onChange(of: syncNotifications) { _, v in Store.shared.syncNotifications = v }
            Toggle(isOn: $notificationSound) {
                SettingLabel(symbol: "speaker.wave.2", title: String(localized: "Play a sound for mirrored notifications"))
            }
            .disabled(!syncNotifications)
            .onChange(of: notificationSound) { _, v in Store.shared.notificationSound = v }
            LabeledContent {
                Text("\(NotificationHistory.shared.entries.count) entries")
            } label: {
                SettingLabel(symbol: "clock.arrow.circlepath", title: String(localized: "History"))
            }
        } header: {
            if section == .sharing { Text("Notifications") }
        }
    }

    private var files: some View {
        Section {
            Toggle(isOn: $fileTransfer) {
                SettingLabel(symbol: "tray.and.arrow.down", title: String(localized: "Receive files"))
            }
            .onChange(of: fileTransfer) { _, v in Store.shared.fileTransfer = v }
            Toggle(isOn: $fileAutoAccept) {
                SettingLabel(symbol: "checkmark.circle", title: String(localized: "Accept files automatically"))
            }
            .disabled(!fileTransfer)
            .onChange(of: fileAutoAccept) { _, v in Store.shared.fileAutoAccept = v }
        } header: {
            Text("Files")
        } footer: {
            Text("Files are saved to Downloads. Auto-accept applies to every paired phone.").formNote()
        }
    }

    private var mirroring: some View {
        Section {
            Toggle(isOn: $mirrorAudio) {
                SettingLabel(symbol: "speaker.wave.2", title: String(localized: "Play the phone's sound on the Mac"))
            }
            .onChange(of: mirrorAudio) { _, v in Store.shared.mirrorAudio = v }
            Toggle(isOn: $mirrorScreenOff) {
                SettingLabel(symbol: "iphone.slash", title: String(localized: "Turn off the phone's screen while mirroring"))
            }
            .onChange(of: mirrorScreenOff) { _, v in Store.shared.mirrorScreenOff = v }
            Toggle(isOn: $mirrorStayAwake) {
                SettingLabel(symbol: "powerplug", title: String(localized: "Keep the phone awake while plugged in"), detail: String(localized: "Prevent sleep while mirroring a phone connected to power."))
            }
            .onChange(of: mirrorStayAwake) { _, v in Store.shared.mirrorStayAwake = v }
            Picker(selection: $mirrorMaxSize) {
                Text("Full").tag(0)
                Text("1920").tag(1920)
                Text("1280").tag(1280)
                Text("1024").tag(1024)
            } label: {
                SettingLabel(symbol: "aspectratio", title: String(localized: "Resolution"), detail: String(localized: "Lower resolutions use less bandwidth."))
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .onChange(of: mirrorMaxSize) { _, v in Store.shared.mirrorMaxSize = v }
            LabeledContent {
                Text(mirrorTools)
            } label: {
                SettingLabel(symbol: "rectangle.on.rectangle", title: "scrcpy")
            }
        } header: {
            Text("Screen mirroring")
        } footer: {
            Text("Uses Wireless debugging or a USB cable. Turn Wireless debugging off on the phone when you no longer need it.").formNote()
        }
    }

    /// Where the running copy of scrcpy comes from, so a bug report can say. Looked up when the
    /// settings open, not on every redraw: it stats a handful of paths.
    @State private var mirrorTools: String = {
        guard let tools = ScreenMirror.Tools.find() else { return String(localized: "Not installed") }
        return tools.server == nil ? tools.scrcpy.path : String(localized: "Included")
    }()

    /// Laid out as System Settings → Software Update: what runs and what is new first, the
    /// automatic switches under it.
    @ViewBuilder
    private var updatesSection: some View {
        Section {
            // The version is the first thing asked for in a bug report; the GitHub mark beside it
            // opens the repository, where the report goes.
            LabeledContent {
                HStack(spacing: Theme.Space.small) {
                    Text(Self.version).textSelection(.enabled)
                    Link(destination: Release.repositoryURL) {
                        Image("GitHubMark")
                            .resizable()
                            .frame(width: 14, height: 14)
                    }
                    .foregroundStyle(.secondary)
                    .help("AndroMac on GitHub")
                    .accessibilityLabel("AndroMac on GitHub")
                }
            } label: {
                SettingLabel(symbol: "info.circle", title: String(localized: "Version"))
            }
            LabeledContent {
                HStack(spacing: Theme.Space.small) {
                    Button("Check now") { Task { await updates.checkNow(manual: true) } }
                        .disabled(updates.checking || updater.phase.busy)
                    if let release = updates.available {
                        if !Updater.canInstall(release) {
                            Button(String(localized: "Open the release page")) {
                                NSWorkspace.shared.open(release.url)
                            }
                        } else if updater.readyLabel == release.label || installFailed {
                            // Downloaded and verified already, or stopped on the way: straight to it.
                            Button(installFailed ? String(localized: "Try again") : String(localized: "Install now")) {
                                Task { await updater.install(release) }
                            }
                            .keyboardShortcut(.defaultAction)
                            .disabled(updater.phase.busy)
                        } else {
                            // The window shows the notes first; Install now is its default button.
                            Button(String(localized: "Install \(release.label)")) {
                                UpdateWindow.show(release)
                            }
                            .keyboardShortcut(.defaultAction)
                            .disabled(updater.phase.busy)
                        }
                    }
                }
            } label: {
                SettingLabel(symbol: updates.available == nil ? "checkmark.circle" : "arrow.down.circle",
                             title: String(localized: "Status"), detail: updateStatus)
            }
            if case .downloading(let percent) = updater.phase {
                ProgressView(value: Double(percent), total: 100)
            }
            if let installStatus {
                Text(installStatus)
                    .font(Theme.Font.label)
                    .foregroundStyle(installFailed ? .red : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        Section {
            Toggle(isOn: $updateCheck) {
                SettingLabel(symbol: "arrow.triangle.2.circlepath", title: String(localized: "Check for updates"))
            }
            .onChange(of: updateCheck) { _, v in
                Store.shared.updateCheck = v
                if v { updates.checkIfDue() }
            }
            Toggle(isOn: $updateAutoInstall) {
                // Homebrew only ever carries stable releases.
                SettingLabel(symbol: "square.and.arrow.down", title: String(localized: "Install updates automatically"),
                             detail: Updater.homebrew != nil && !updateBeta
                                ? String(localized: "Updates through Homebrew") : String(localized: "Updates itself"))
            }
            .onChange(of: updateAutoInstall) { _, v in
                Store.shared.updateAutoInstall = v
                if !v { updater.cancelWaiting() }
            }
            Toggle(isOn: $updateBeta) {
                SettingLabel(symbol: "moon.stars", title: String(localized: "Nightly builds"),
                             detail: String(localized: "Use development builds on this Mac and its paired phones."))
            }
            .onChange(of: updateBeta) { _, v in
                // Already stored: the phone moved its switch and this one followed.
                guard v != Store.shared.updateBeta else { return }
                Store.shared.updateBeta = v
                updates.channelChanged()
                // One channel on both sides: the phones move their own switch (PROTOCOL §5).
                Task { await Server.shared.send(["t": "update_channel", "nightly": v]) }
            }
            .onReceive(updates.$followedChannel) { _ in updateBeta = Store.shared.updateBeta }
        } header: {
            Text("Automatic updates")
        } footer: {
            Text("Asks api.github.com once a day, sending only the app version.").formNote()
        }
    }

    @ViewBuilder
    private var devices: some View {
        // One section per pairing, so several phones are as visible here as in the panel, each
        // with its own switch. Trust is per device, so removing it is per device too; "Forget all"
        // is the old single-phone Unpair, kept for the case where you are handing the Mac on.
        ForEach(Store.shared.pairedDevices) { device in
            Section {
                LabeledContent {
                    Button("Forget", role: .destructive) { unpair(device.id) }
                        .controlSize(.small)
                } label: {
                    TimelineView(.everyMinute) { context in
                        SettingLabel(symbol: "smartphone",
                                     title: AppState.displayName(device.name) ?? String(localized: "Phone"),
                                     detail: deviceDetail(device, now: context.date))
                    }
                    // What tells two phones of the same model apart, for whoever needs it.
                    .help([device.lastAddress, device.shortFingerprint].compactMap { $0 }.joined(separator: " · "))
                }
                // Messages follows the panel's phone, so opening it here selects this one.
                if state.devices.first(where: { $0.id == device.id })?.caps.contains("sms") == true {
                    LabeledContent {
                        Button("Open") {
                            state.showMessages(for: device.id)
                        }
                        .controlSize(.small)
                    } label: {
                        SettingLabel(symbol: "message", title: String(localized: "Messages"))
                    }
                }
            }
        }

        if Store.shared.pairedDevices.count != 1 {
            Section {
                if Store.shared.pairedDevices.isEmpty {
                    Text("Open AndroMac on the phone to pair it.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    // It also wipes both histories and the app list, so it asks first.
                    Button("Forget all devices", role: .destructive) { confirmForgetAll = true }
                        .confirmationDialog("Forget all devices?", isPresented: $confirmForgetAll) {
                            Button("Forget all devices", role: .destructive) { unpair(nil) }
                        } message: {
                            Text("Every phone has to pair again. The notification and clipboard histories are cleared.")
                        }
                }
            }
        }

        Section {
            LabeledContent {
                Text(Store.shared.deviceName)
            } label: {
                SettingLabel(symbol: "laptopcomputer", title: String(localized: "This Mac"))
            }
        }
        if !state.macEndpoints.isEmpty {
            Section("This Mac’s addresses") {
                ForEach(state.macEndpoints, id: \.self) { endpoint in
                    LabeledContent {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(endpoint, forType: .string)
                        } label: {
                            Label("Copy address", systemImage: "doc.on.doc")
                                .labelStyle(.iconOnly)
                        }
                        .controlSize(.small)
                        .help("Copy address")
                    } label: {
                        Text(endpoint)
                            .monospaced()
                            .textSelection(.enabled)
                    }
                }
            }
        }

        // What every phone reports about itself; off, the phone never sends it.
        Section("Battery and media") {
            Toggle(isOn: $syncBattery) {
                SettingLabel(symbol: "battery.75percent", title: String(localized: "Show the phone's battery"))
            }
            .onChange(of: syncBattery) { _, v in Store.shared.syncBattery = v }
            Toggle(isOn: $lowBatteryAlert) {
                SettingLabel(symbol: "battery.25percent", title: String(localized: "Alert me on low battery"))
            }
            .disabled(!syncBattery)
            .onChange(of: lowBatteryAlert) { _, v in Store.shared.lowBatteryAlert = v }
            Picker(selection: $lowBatteryThreshold) {
                ForEach([10, 15, 20, 30], id: \.self) { Text("\($0)%").tag($0) }
            } label: {
                SettingLabel(symbol: "gauge.with.dots.needle.33percent", title: String(localized: "Alert threshold"))
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .disabled(!syncBattery || !lowBatteryAlert)
            .onChange(of: lowBatteryThreshold) { _, v in Store.shared.lowBatteryThreshold = v }
            Toggle(isOn: $syncMedia) {
                SettingLabel(symbol: "music.note", title: String(localized: "Show what's playing"))
            }
            .onChange(of: syncMedia) { _, v in
                Store.shared.syncMedia = v
                // The device card reads the switch from `Store`, which publishes nothing:
                // without this the last track stays on screen until something else redraws.
                if !v { state.objectWillChange.send() }
            }
        }

        // The APK has to get onto the phone somehow, and typing a GitHub URL on a phone keyboard
        // is the worst part of setting this up. The code is drawn locally from a constant; it
        // fetches nothing and works with the update check switched off.
        Section {
            LabeledContent {
                QRCode(Release.latestURL)
            } label: {
                SettingLabel(symbol: "qrcode", title: String(localized: "Get the app on the phone"), detail: String(localized: "Scan to download it from GitHub"))
            }
        }
    }

    /// The macOS grants, the same live list as the welcome window's. Android's own grants are not
    /// repeated here: the phone is where they are changed.
    private var permissions: some View {
        Section {
            PermissionList()
        } header: {
            Text("Permissions")
        } footer: {
            Text("Android permissions are on the phone, in AndroMac → Permissions").formNote()
        }
        .onAppear { SystemPermissions.shared.refresh() }
    }

    /// Said once, here, at the top of Privacy: it used to appear on the panel, in the footer and
    /// twice in Advanced, which is three times more often than anyone needs to read it.
    private var encryption: some View {
        Section {
            SettingLabel(symbol: "lock.shield",
                         title: String(localized: "End-to-end encrypted"),
                         detail: String(localized: "Sync is end-to-end encrypted over Wi-Fi or your own VPN. AndroMac uses no account or cloud service."))
        } footer: {
            Text("Stored only on this Mac. Cleared when you forget all devices.").formNote()
        }
    }

    /// What a bug report or a curious user asks for, and nobody changes day to day.
    @ViewBuilder
    private var advanced: some View {
        Section {
            LabeledContent {
                Text(NetworkInfo.localIPv4() ?? String(localized: "no local network")).textSelection(.enabled)
            } label: {
                SettingLabel(symbol: "wifi", title: String(localized: "This Mac's address"))
            }
            LabeledContent {
                Text(verbatim: "_andromac._tcp").textSelection(.enabled)
            } label: {
                SettingLabel(symbol: "bonjour", title: String(localized: "Bonjour service"))
            }
            LabeledContent {
                Button("Open Local Network settings") { SystemPermissions.openSettings(.localNetwork) }
            } label: {
                SettingLabel(symbol: "network", title: String(localized: "Local Network"))
            }
        } header: {
            Text("Network")
        } footer: {
            Text("Bonjour finds the Mac on Wi-Fi. For VPN addresses, see Settings → Phones.").formNote()
        }

        MetricsSection()

        Section {
            LabeledContent {
                Button("Show welcome again") { OnboardingWindow.show() }
            } label: {
                SettingLabel(symbol: "hand.wave", title: String(localized: "Setup"))
            }
            LabeledContent {
                Button("Reset AndroMac…", role: .destructive) { confirmReset = true }
                .confirmationDialog("Reset AndroMac?", isPresented: $confirmReset) {
                    Button("Reset AndroMac", role: .destructive) {
                        Task {
                            await Store.shared.resetEverything()
                            // A demo relaunch would start the real app; it only resets in memory.
                            if !DemoMode.isOn { SettingsList.relaunch() }
                        }
                    }
                } message: {
                    Text("Erases the paired phones, the notification and clipboard histories, their pictures, the app icons, all settings and this Mac's identity key. Every phone has to pair again.")
                }
            } label: {
                SettingLabel(symbol: "arrow.counterclockwise", title: String(localized: "Reset AndroMac"),
                             detail: String(localized: "Erases everything AndroMac keeps on this Mac, then restarts it."))
            }
        }
    }

    /// Fingerprint and reachability: enough to tell two phones of the same model apart, and to see
    /// which one the Mac is actually talking to right now. The panel's three words for it.
    /// State, then what tells two phones apart: where it is on the Wi-Fi and when it was last here.
    private func deviceDetail(_ device: PairedDevice, now: Date) -> String {
        let parts: [String?]
        if let live = state.devices.first(where: { $0.id == device.id }) {
            parts = [String(localized: "Connected")]
        } else {
            parts = [String(localized: "Offline"),
                     device.lastSeen.map { String(localized: "last seen \(RelativeTime.string($0, now: now))") }]
        }
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    /// Forget one device, or every device when `id` is nil. A forgotten phone is hung up on at
    /// once; forgetting one leaves the other phones connected (PROTOCOL §3).
    private func unpair(_ id: String?) {
        if let id {
            Store.shared.unpair(id: id)
            Task { await Server.shared.disconnect(id) }
            return
        } else {
            Store.shared.unpairAll()
            NotificationHistory.shared.clear()
            ClipboardHistory.shared.clear()
            AppModes.shared.clear()
            IconCache.shared.clear()
        }
        Task { await Server.shared.stop(); await Server.shared.start() }
    }

    /// System language or an explicit choice: reading the global domain returns the system's own
    /// list (such as "tr-TR"), which meant the "System" option never appeared selected.
    private static var selectedLanguage: String {
        let domain = UserDefaults.standard
            .persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        return (domain["AppleLanguages"] as? [String])?.first ?? ""
    }

    private static var languages: [String] {
        Bundle.main.localizations.filter { $0 != "Base" }.sorted()
    }

    /// The language's own endonym ("English", "Deutsch"); the code itself if the system does not know it.
    private static func languageName(_ code: String) -> String {
        (Locale.current.localizedString(forIdentifier: code) ?? code).capitalized
    }

    /// The new copy starts once this one has exited; SingleInstance would turn it away before.
    private static func relaunch() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; open \"$2\"",
                          "relaunch", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath]
        try? task.run()
        NSApp.terminate(nil)
    }

    /// What the installer is doing, or why it stopped. Nil while it has nothing to say.
    private var installStatus: String? {
        switch updater.phase {
        case .idle:
            guard updater.readyLabel != nil else { return nil }
            return String(localized: "Ready to install. AndroMac restarts into it when it is not in use.")
        case .downloading(let percent): return String(localized: "Downloading… \(percent)%")
        case .verifying: return String(localized: "Checking the download against the release checksum…")
        case .installing: return String(localized: "Installing. AndroMac will restart itself.")
        case .failed(let reason): return reason
        }
    }

    private var installFailed: Bool {
        if case .failed = updater.phase { return true }
        return false
    }

    private var updateStatus: String {
        if updates.checking { return String(localized: "Checking…") }
        if let error = updates.lastError { return String(localized: "Could not reach GitHub · \(error)") }
        guard let checked = updates.lastChecked else { return String(localized: "Never checked") }
        let ago = checked.formatted(.relative(presentation: .named))
        if let release = updates.available {
            return String(localized: "\(release.label) available · checked \(ago)")
        }
        return String(localized: "Up to date · checked \(ago)")
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        let commit = info?["AndroMacCommit"] as? String ?? "local"
        return "\(short) (\(build) · \(commit))"
    }
}

extension View {
    /// A section footer: one quiet line, leading like System Settings (a grouped form centres or
    /// trails it otherwise).
    func formNote() -> some View {
        self.font(Theme.Font.label)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Sidebar pages and the two settings inspectors attached to history pages.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general, devices, sharing, calls, updates, privacy, advanced, notifications, clipboard

    var id: String { rawValue }

    static let sidebar: [Self] = [.general, .devices, .sharing, .calls, .updates, .privacy, .advanced]

    var title: LocalizedStringKey {
        switch self {
        case .general: return "General"
        case .devices: return "Phones"
        case .sharing: return "Sync & sharing"
        case .calls: return "Calls & screen"
        case .updates: return "Software Update"
        case .privacy: return "Privacy & security"
        case .advanced: return "Advanced"
        case .notifications: return "Notifications"
        case .clipboard: return "Clipboard"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .devices: return "iphone"
        case .sharing: return "arrow.left.arrow.right"
        case .calls: return "phone"
        case .updates: return "arrow.down.circle"
        case .privacy: return "checkmark.shield"
        case .advanced: return "slider.horizontal.3"
        case .notifications: return "bell.badge"
        case .clipboard: return "clipboard"
        }
    }
}

/// The top of every settings page, as System Settings has it: the sidebar row's icon square, the
/// page's name and a line on what it holds.
private struct SettingsHeader: View {
    let section: SettingsSection

    private var tab: MainWindow.Tab { .setting(section) }

    var body: some View {
        HStack(spacing: Theme.Space.medium) {
            AppIconSquare(systemImage: tab.tileSymbol, tint: tab.tint, size: Theme.Size.headerIcon)
            Text(section.title).font(Theme.Font.heading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, Theme.Space.small)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The counters, in a view of their own: `LinkStats` publishes on every message, and observed from
/// `SettingsList` it redrew every section of Settings for each ping and file chunk.
private struct MetricsSection: View {

    @ObservedObject private var stats = LinkStats.shared

    var body: some View {
        Section {
            row("clock", String(localized: "Uptime"), stats.formattedUptime())
            row("bubble.left.and.bubble.right", String(localized: "Messages"),
                String(localized: "\(stats.sent) sent · \(stats.received) received"))
            row("speedometer", String(localized: "Messages / hour"), String(format: "%.1f", stats.messagesPerHour))
            row("arrow.up.arrow.down", String(localized: "Traffic"), stats.formattedBytes())
            row("arrow.clockwise", String(localized: "Reconnects"), "\(stats.reconnects)")
            let topTypes = stats.topTypes
            if !topTypes.isEmpty {
                row("chart.bar", String(localized: "Most frequent"),
                    topTypes.map { "\($0.type) ×\($0.count)" }.joined(separator: ", "))
            }
            LabeledContent {
                Button("Reset counters") { stats.reset() }
            } label: {
                EmptyView()
            }
        } header: {
            Text("Metrics")
        }
    }

    private func row(_ symbol: String, _ title: String, _ value: String) -> some View {
        LabeledContent {
            Text(verbatim: value)
        } label: {
            SettingLabel(symbol: symbol, title: title)
        }
    }
}
