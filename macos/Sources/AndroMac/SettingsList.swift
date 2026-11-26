import AndroMacKit
import AppKit
import SwiftUI

// MARK: - Settings

struct SettingsList: View {

    @EnvironmentObject private var state: AppState
    @State private var showBatteryInMenuBar = Store.shared.showBatteryInMenuBar
    @State private var launchAtLogin = Store.shared.launchAtLogin
    @State private var launchError: String?
    @AppStorage("colorIcons") private var colorIcons = false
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
            Section {
                SettingsHeader(section: section)
                    .listRowBackground(Color.clear)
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
            case .privacy:
                permissions
                updatesSection
                Section {
                    DisclosureGroup("Advanced") { advanced }
                }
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
                Text("Open at login")
                Text("Start AndroMac when you sign in to this Mac.")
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
                Text("Show battery percentage in the menu bar")
                Text("See the selected phone’s battery next to the AndroMac icon.")
            }
            .onChange(of: showBatteryInMenuBar) { _, v in
                state.showBatteryInMenuBar = v
            }

            Toggle(isOn: $colorIcons) {
                Text("Colored icons")
                Text("Use colored icons in the sidebar and menu bar panel.")
            }

            Picker(selection: $language) {
                Text("System").tag("")
                // The .lproj folders in the bundle determine the list: adding a new translation
                // only means dropping in the file, no code changes here.
                ForEach(SettingsList.languages, id: \.self) { code in
                    Text(SettingsList.languageName(code)).tag(code)
                }
            } label: {
                Text("Language")
                Text("Applies after restarting AndroMac.")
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

        // The version is the first thing asked for in a bug report; the GitHub mark beside it opens
        // the repository, where the report goes.
        Section {
            LabeledContent("Version") {
                HStack(spacing: Theme.Space.small) {
                    Text(Self.version)
                    Link(destination: Release.repositoryURL) {
                        Image("GitHubMark")
                            .resizable()
                            .frame(width: 14, height: 14)
                    }
                    .foregroundStyle(.secondary)
                    .help("AndroMac on GitHub")
                    .accessibilityLabel("AndroMac on GitHub")
                }
            }
            LabeledContent("Setup") {
                Button("Show welcome again") { OnboardingWindow.show() }
            }
        }

        Section {
            DisclosureGroup("Advanced") {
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
                Text("Erases everything AndroMac keeps on this Mac, then restarts it.").formNote()
            }
        }
    }

    // These controls are also available beside their history lists.
    private var clipboard: some View {
        Section {
            Toggle(isOn: $syncClipboard) {
                Text("Sync clipboard")
                Text("Share copied text between this Mac and your phones.")
            }
            .onChange(of: syncClipboard) { _, v in
                Store.shared.syncClipboard = v
                Task { await ClipboardWatcher.shared.refresh() }
            }
            Picker(selection: $clipboardAutoSend) {
                Text("Automatically, when I copy").tag(true)
                Text("Only when I ask").tag(false)
            } label: {
                Text("Send automatically")
                Text("Choose when the Mac sends copied text to your phones.")
            }
            .disabled(!syncClipboard)
            .onChange(of: clipboardAutoSend) { _, v in
                Store.shared.clipboardAutoSend = v
                Task { await ClipboardWatcher.shared.refresh() }
            }

            Toggle(isOn: $clipboardSkipSensitive) {
                Text("Never send a concealed clipboard")
                Text("Keep copies marked as private on this Mac.")
            }
            .disabled(!syncClipboard)
            .onChange(of: clipboardSkipSensitive) { _, v in Store.shared.clipboardSkipSensitive = v }

            Toggle(isOn: $clipboardPull) {
                Text("Ask the phone for its clipboard when the panel opens")
                Text("Fetch the latest copy when you open the menu bar panel.")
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
                Text("Mirror notifications")
                Text("Show phone notifications on this Mac.")
            }
            .onChange(of: syncNotifications) { _, v in Store.shared.syncNotifications = v }
            Toggle(isOn: $notificationSound) {
                Text("Play a sound for mirrored notifications")
                Text("Play a sound when a phone notification appears.")
            }
            .disabled(!syncNotifications)
            .onChange(of: notificationSound) { _, v in Store.shared.notificationSound = v }
            LabeledContent("History",
                           value: String(localized: "\(NotificationHistory.shared.entries.count) entries"))
        } header: {
            if section == .sharing { Text("Notifications") }
        }
    }

    private var files: some View {
        Section {
            Toggle(isOn: $fileTransfer) {
                Text("Receive files")
                Text("Save files from paired phones to Downloads.")
            }
            .onChange(of: fileTransfer) { _, v in Store.shared.fileTransfer = v }
            Toggle(isOn: $fileAutoAccept) {
                Text("Accept files automatically")
                Text("Accept files from paired phones without asking.")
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
                Text("Play the phone's sound on the Mac")
                Text("Use the Mac’s speakers while mirroring.")
            }
            .onChange(of: mirrorAudio) { _, v in Store.shared.mirrorAudio = v }
            Toggle(isOn: $mirrorScreenOff) {
                Text("Turn off the phone's screen while mirroring")
                Text("Keep the phone’s display dark while its screen is on the Mac.")
            }
            .onChange(of: mirrorScreenOff) { _, v in Store.shared.mirrorScreenOff = v }
            Toggle(isOn: $mirrorStayAwake) {
                Text("Keep the phone awake while plugged in")
                Text("Prevent sleep while mirroring a phone connected to power.")
            }
            .onChange(of: mirrorStayAwake) { _, v in Store.shared.mirrorStayAwake = v }
            Picker(selection: $mirrorMaxSize) {
                Text("Full").tag(0)
                Text("1920").tag(1920)
                Text("1280").tag(1280)
                Text("1024").tag(1024)
            } label: {
                Text("Resolution")
                Text("Lower resolutions use less bandwidth.")
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .onChange(of: mirrorMaxSize) { _, v in Store.shared.mirrorMaxSize = v }
            LabeledContent("scrcpy", value: mirrorTools)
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

    private var updatesSection: some View {
        Section {
            Toggle(isOn: $updateCheck) {
                Text("Check for updates")
                Text("Look for new versions once a day.")
            }
            .onChange(of: updateCheck) { _, v in
                Store.shared.updateCheck = v
                if v { updates.checkIfDue() }
            }
            Toggle(isOn: $updateAutoInstall) {
                Text("Install updates automatically")
                // Homebrew only ever carries stable releases.
                Text(Updater.homebrew != nil && !updateBeta ? "Updates through Homebrew" : "Updates itself")
            }
            .onChange(of: updateAutoInstall) { _, v in
                Store.shared.updateAutoInstall = v
                if !v { updater.cancelWaiting() }
            }
            Toggle(isOn: $updateBeta) {
                Text("Nightly builds")
                Text("Use development builds on this Mac and its paired phones.")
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
            LabeledContent("Status", value: updateStatus)
            HStack {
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
            if case .downloading(let percent) = updater.phase {
                ProgressView(value: Double(percent), total: 100)
            }
            if let installStatus {
                Text(installStatus)
                    .font(Theme.Font.label)
                    .foregroundStyle(installFailed ? .red : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("Updates")
        } footer: {
            Text("Asks api.github.com once a day, sending only the app version.").formNote()
        }
    }

    @ViewBuilder
    private var devices: some View {
        Section {
            LabeledContent("This Mac", value: Store.shared.deviceName)
        }
        if !state.macEndpoints.isEmpty {
            Section("Reach this Mac at") {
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

        // One section per pairing, so several phones are as visible here as in the panel, each
        // with its own switch. Trust is per device, so removing it is per device too; "Forget all"
        // is the old single-phone Unpair, kept for the case where you are handing the Mac on.
        ForEach(Store.shared.pairedDevices) { device in
            Section {
                LabeledContent {
                    Button("Forget", role: .destructive) { unpair(device.id) }
                        .controlSize(.small)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppState.displayName(device.name) ?? String(localized: "Phone"))
                        TimelineView(.everyMinute) { context in
                            Text(deviceDetail(device, now: context.date))
                        }
                        .font(Theme.Font.label)
                        .foregroundStyle(.secondary)
                    }
                }
                // The phone's own switch, mirrored: flipping either flips both (PROTOCOL §3).
                Toggle(isOn: Binding(
                    get: { !device.paused },
                    set: { on in Task { await Server.shared.setAutoConnect(on, for: device.id) } }
                )) {
                    Text("Connect automatically")
                    Text("Reconnect when the phone and Mac are on the same network.")
                }
                // Messages follows the panel's phone, so opening it here selects this one.
                if state.devices.first(where: { $0.id == device.id })?.caps.contains("sms") == true {
                    LabeledContent("Messages") {
                        Button("Open") {
                            state.showMessages(for: device.id)
                        }
                        .controlSize(.small)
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

        // What every phone reports about itself; off, the phone never sends it.
        Section("Battery and media") {
            Toggle(isOn: $syncBattery) {
                Text("Show the phone's battery")
                Text("Show the charge level and charging status.")
            }
            .onChange(of: syncBattery) { _, v in Store.shared.syncBattery = v }
            Toggle(isOn: $lowBatteryAlert) {
                Text("Alert me on low battery")
                Text("Get a notification when the phone needs charging.")
            }
            .disabled(!syncBattery)
            .onChange(of: lowBatteryAlert) { _, v in Store.shared.lowBatteryAlert = v }
            Picker(selection: $lowBatteryThreshold) {
                ForEach([10, 15, 20, 30], id: \.self) { Text("\($0)%").tag($0) }
            } label: {
                Text("Alert threshold")
                Text("Choose the battery level that triggers the alert.")
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .disabled(!syncBattery || !lowBatteryAlert)
            .onChange(of: lowBatteryThreshold) { _, v in Store.shared.lowBatteryThreshold = v }
            Toggle(isOn: $syncMedia) {
                Text("Show what's playing")
                Text("Show the current track and playback controls in the panel.")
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
                Text("Get the app on the phone")
                Text("Scan to download it from GitHub")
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

    /// What a bug report or a curious user asks for, and nobody changes day to day.
    @ViewBuilder
    private var advanced: some View {
        Section {
            // Said once, here, next to the one setting that can send anything off the machine.
            // It used to appear on the panel, in the footer and twice in this section, which is
            // three times more often than anyone needs to read it.
            Label {
                Text("Sync is end-to-end encrypted over Wi-Fi or your own VPN. AndroMac uses no account or cloud service.")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "lock.shield").foregroundStyle(.secondary)
            }
        } footer: {
            Text("Stored only on this Mac. Cleared when you forget all devices.").formNote()
        }

        Section {
            LabeledContent("This Mac's address", value: NetworkInfo.localIPv4() ?? String(localized: "no local network"))
            LabeledContent("Bonjour service", value: "_andromac._tcp")
            Button("Open Local Network settings") { SystemPermissions.openSettings(.localNetwork) }
        } header: {
            Text("Network")
        } footer: {
            Text("Bonjour finds the Mac on Wi-Fi. For VPN addresses, see Settings → Phones.").formNote()
        }

        MetricsSection()
    }

    /// Fingerprint and reachability: enough to tell two phones of the same model apart, and to see
    /// which one the Mac is actually talking to right now. The panel's three words for it.
    /// State, then what tells two phones apart: where it is on the Wi-Fi and when it was last here.
    private func deviceDetail(_ device: PairedDevice, now: Date) -> String {
        let parts: [String?]
        if let live = state.devices.first(where: { $0.id == device.id }) {
            parts = [String(localized: "Connected"), live.host]
        } else if device.paused {
            parts = [String(localized: "Auto-connect off")]
        } else {
            parts = [String(localized: "Offline"),
                     device.lastSeen.map { String(localized: "last seen \(RelativeTime.string($0, now: now))") },
                     device.lastAddress]
        }
        return (parts.compactMap { $0 } + [device.shortFingerprint]).joined(separator: " · ")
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
    case general, devices, sharing, calls, privacy, notifications, clipboard

    var id: String { rawValue }

    static let sidebar: [Self] = [.general, .devices, .sharing, .calls, .privacy]

    var title: LocalizedStringKey {
        switch self {
        case .general: return "General"
        case .devices: return "Phones"
        case .sharing: return "Sync & sharing"
        case .calls: return "Calls & screen"
        case .privacy: return "Privacy & updates"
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
        case .privacy: return "checkmark.shield"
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

    private var summary: LocalizedStringKey {
        switch section {
        case .general: return "Startup, language and the menu bar."
        case .devices: return "Pairing, connections, battery and media."
        case .sharing: return "Choose what moves between your phones and this Mac."
        case .calls: return "Use your Mac for phone calls and screen mirroring."
        case .privacy: return "Manage macOS permissions and AndroMac updates."
        case .notifications: return "Which phone notifications reach this Mac."
        case .clipboard: return "How copies move between the phone and this Mac."
        }
    }

    var body: some View {
        HStack(spacing: Theme.Space.medium) {
            AppIconSquare(systemImage: tab.tileSymbol, tint: tab.tint, size: Theme.Size.headerIcon)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                if section == .notifications || section == .clipboard {
                    Text(section.title).font(Theme.Font.heading)
                }
                Text(summary)
                    .font(Theme.Font.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
            LabeledContent("Uptime", value: stats.formattedUptime())
            LabeledContent("Messages",
                           value: String(localized: "\(stats.sent) sent · \(stats.received) received"))
            LabeledContent("Messages / hour", value: String(format: "%.1f", stats.messagesPerHour))
            LabeledContent("Traffic", value: stats.formattedBytes())
            LabeledContent("Reconnects", value: "\(stats.reconnects)")
            if !stats.topTypes.isEmpty {
                LabeledContent(
                    "Most frequent",
                    value: stats.topTypes.map { "\($0.type) ×\($0.count)" }
                        .joined(separator: ", ")
                )
            }
            Button("Reset counters") { stats.reset() }
        } header: {
            Text("Metrics")
        } footer: {
            Text("Idle baseline is about 30 messages per hour for each connected phone.").formNote()
        }
    }
}
