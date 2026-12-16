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
    @AppStorage("fullAlert") private var fullAlert = false
    @State private var lowBatteryAlert = Store.shared.lowBatteryAlert
    @State private var lowBatteryThreshold = Store.shared.lowBatteryThreshold
    @AppStorage("clipboardDays") private var clipboardDays = 0
    @AppStorage("muteEnd") private var muteEnd = 0.0
    @AppStorage("notificationDays") private var notificationDays = 0
    @AppStorage("appNameOnly") private var appNameOnly = false
    @State private var quietWhileInUse = Store.shared.quietWhileInUse
    @State private var notificationSound = Store.shared.notificationSound
    /// Picked in the main window's sidebar.
    let section: SettingsSection
    @ObservedObject private var transfer = FileTransfer.shared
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
            case .privacy:
                permissions
                UpdateSettings()
                Section {
                    TitleDisclosure("Advanced") { advanced }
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
                Text("Show phone battery in the menu bar")
            }
            .onChange(of: showBatteryInMenuBar) { _, v in
                state.showBatteryInMenuBar = v
            }
        }

        Section {
            AppearancePicker()
            AccentPicker()

            Toggle(isOn: $colorIcons) {
                Text("Use colored icons")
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
            TitleDisclosure("Advanced") {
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
                    Text("Reset AndroMac")
                    Text("Erases everything AndroMac keeps on this Mac, then restarts it.")
                }
            }
        }
    }

    // These controls are also available beside their history lists.
    private var clipboard: some View {
        Section {
            Picker("Delete old entries", selection: $clipboardDays) {
                Text("Never").tag(0)
                Text("1 day").tag(1)
                Text("7 days").tag(7)
                Text("30 days").tag(30)
            }
            Toggle(isOn: $syncClipboard) {
                Text("Sync clipboard")
            }
            .onChange(of: syncClipboard) { _, v in
                Store.shared.syncClipboard = v
                Task { await ClipboardWatcher.shared.refresh() }
            }
            let layout = section == .clipboard
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.tight))
                : AnyLayout(HStackLayout())
            layout {
                Text("Send to phone")
                if section != .clipboard { Spacer() }
                Picker("Send to phone", selection: $clipboardAutoSend) {
                    Text("When I copy").tag(true)
                    Text("Only when I ask").tag(false)
                }
                .labelsHidden()
                .fixedSize()
            }
            .disabled(!syncClipboard)
            .onChange(of: clipboardAutoSend) { _, v in
                Store.shared.clipboardAutoSend = v
                Task { await ClipboardWatcher.shared.refresh() }
            }

            Toggle(isOn: $clipboardSkipSensitive) {
                Text("Keep private copies on this Mac")
            }
            .disabled(!syncClipboard)
            .onChange(of: clipboardSkipSensitive) { _, v in Store.shared.clipboardSkipSensitive = v }

            Toggle(isOn: $clipboardPull) {
                Text("Get the phone’s clipboard when opening the panel")
            }
            .disabled(!syncClipboard)
            .onChange(of: clipboardPull) { _, v in Store.shared.clipboardPull = v }
        } header: {
            if section == .sharing { Text("Clipboard") }
        } footer: {
            // Being straight about the asymmetry is better than a symmetric-looking setting that
            // silently does nothing in one direction.
            Text("To skip confirmation, allow AndroMac to display over other apps on the phone.").formNote()
        }
    }

    private var notifications: some View {
        Section {
            Picker("Delete old entries", selection: $notificationDays) {
                Text("Never").tag(0)
                Text("1 day").tag(1)
                Text("7 days").tag(7)
                Text("30 days").tag(30)
            }
            LabeledContent("Mute all notifications") {
                Menu {
                    ForEach(Snooze.options, id: \.self) { option in
                        Button(option.label) { option.select() }
                    }
                } label: {
                    let end = Date(timeIntervalSince1970: muteEnd)
                    if !Snooze.active { Text("Off") }
                    else { Text(end == .distantFuture ? Snooze.indefinite.label : end.formatted()) }
                }.fixedSize()
            }
            .task(id: muteEnd) {
                let end = Date(timeIntervalSince1970: muteEnd)
                guard end > Date(), end < .distantFuture else { return }
                try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow), tolerance: .seconds(1))
                if !Task.isCancelled && !DemoMode.isOn && !Snooze.active { muteEnd = 0 }
            }
            Toggle(isOn: $syncNotifications) {
                Text("Show phone notifications")
            }
            .onChange(of: syncNotifications) { _, v in Store.shared.syncNotifications = v }
            if Store.shared.pairedDevices.count > 1 {
                ForEach(Store.shared.pairedDevices) { phone in
                    PhoneAlerts(phone: phone).disabled(!syncNotifications)
                }
            }
            Toggle(isOn: $quietWhileInUse) {
                Text("Silence alerts while using the phone")
                Text("Calls and verification codes still alert you.")
            }
            .disabled(!syncNotifications)
            .onChange(of: quietWhileInUse) { _, v in Store.shared.quietWhileInUse = v }
            Toggle(isOn: $appNameOnly) {
                Text("Show only the app name in banners")
                Text("The panel and history keep what the phone sends. Title only limits what leaves the phone.")
            }
            .disabled(!syncNotifications)
            Toggle(isOn: $notificationSound) {
                Text("Play notification sounds")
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
            }
            .onChange(of: fileTransfer) { _, v in Store.shared.fileTransfer = v }
            Toggle(isOn: $fileAutoAccept) {
                Text("Accept files from all paired phones without asking")
            }
            .disabled(!fileTransfer)
            .onChange(of: fileAutoAccept) { _, v in Store.shared.fileAutoAccept = v }
            LabeledContent("Save files to") {
                Button(transfer.folderPath.isEmpty ? String(localized: "Downloads") : transfer.folderPath) {
                    transfer.chooseFolder()
                }.lineLimit(1).truncationMode(.middle)
                if !transfer.folderPath.isEmpty {
                    Button("Use Downloads") { try? transfer.setFolder(nil) }
                }
            }
        } header: {
            Text("Files")
        }
    }

    private var mirroring: some View {
        Section {
            MirrorOptions(device: state.focusedDevice?.id)
            Text("Left ⌘ or ⌥ with G for actual size, W to fit the window, R to rotate or F for full screen.").formNote()
            ScrcpySettings()
        } header: {
            Text("Screen mirroring")
        } footer: {
            Text("Uses Wireless debugging or a USB cable. Turn Wireless debugging off on the phone when you no longer need it.").formNote()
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
                    Button("Forget…", role: .destructive) {
                        DeviceCard.confirmForget(device, title: DeviceCard.name(device, nil))
                    }
                        .controlSize(.small)
                } label: {
                    VStack(alignment: .leading, spacing: Theme.Space.tight) {
                        Text(AppState.displayName(device.name) ?? String(localized: "Phone"))
                        TimelineView(.everyMinute) { context in
                            Text(deviceDetail(device, now: context.date))
                        }
                        .font(Theme.Font.label)
                        .foregroundStyle(.secondary)
                        // What tells two phones of the same model apart, for whoever needs it.
                        .help([device.lastAddress, device.shortFingerprint].compactMap { $0 }.joined(separator: " · "))
                    }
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
                            Button("Forget all devices", role: .destructive) { unpairAll() }
                        } message: {
                            Text("Every phone has to pair again. The notification and clipboard histories are cleared.")
                        }
                }
            }
        }

        Section {
            LabeledContent("This Mac", value: Store.shared.deviceName)
        }
        Section("Battery and media") {
            Toggle(isOn: $syncBattery) {
                Text("Show the phone's battery")
            }
            .onChange(of: syncBattery) { _, v in Store.shared.syncBattery = v }
            Toggle("Alert me when fully charged", isOn: $fullAlert).disabled(!syncBattery)
            Toggle(isOn: $lowBatteryAlert) {
                Text("Alert me on low battery")
            }
            .disabled(!syncBattery)
            .onChange(of: lowBatteryAlert) { _, v in Store.shared.lowBatteryAlert = v }
            Picker(selection: $lowBatteryThreshold) {
                ForEach([10, 15, 20, 30], id: \.self) { Text("\($0)%").tag($0) }
            } label: {
                Text("Alert at")
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .disabled(!syncBattery || !lowBatteryAlert)
            .onChange(of: lowBatteryThreshold) { _, v in Store.shared.lowBatteryThreshold = v }
            Toggle(isOn: $syncMedia) {
                Text("Show what’s playing on the phone")
            }
            .onChange(of: syncMedia) { _, v in
                Store.shared.syncMedia = v
                // The device card reads the switch from `Store`, which publishes nothing:
                // without this the last track stays on screen until something else redraws.
                if !v { state.objectWillChange.send() }
            }
        }

        if !state.macEndpoints.isEmpty {
            Section {
                TitleDisclosure("This Mac’s addresses") {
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
            Text("On the phone, open AndroMac → Permissions.").formNote()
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
            Text("Forgetting all phones clears notification and clipboard history on this Mac.").formNote()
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
        if state.devices.contains(where: { $0.id == device.id }) {
            parts = [String(localized: "Connected")]
        } else {
            parts = [String(localized: "Offline"),
                     device.lastSeen.map { String(localized: "last seen \(RelativeTime.string($0, now: now))") }]
        }
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    private func unpairAll() {
        Store.shared.unpairAll()
        NotificationHistory.shared.clear()
        ClipboardHistory.shared.clear()
        AppModes.shared.clear()
        IconCache.shared.clear()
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

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        let commit = info?["AndroMacCommit"] as? String ?? "local"
        return "\(short) (\(build) · \(commit))"
    }
}

private struct UpdateSettings: View {
    @ObservedObject private var updates = UpdateCheck.shared
    @ObservedObject private var updater = Updater.shared
    @State private var updateCheck = Store.shared.updateCheck
    @State private var updateAutoInstall = Store.shared.updateAutoInstall
    @State private var updateBeta = Store.shared.updateBeta

    var body: some View {
        Section {
            Toggle(isOn: $updateCheck) {
                Text("Check for updates daily")
            }
            .onChange(of: updateCheck) { _, v in
                Store.shared.updateCheck = v
                if v { updates.checkIfDue() }
            }
            Toggle(isOn: $updateAutoInstall) {
                Text("Install AndroMac updates automatically")
                // Homebrew only ever carries stable releases.
                if Updater.homebrew != nil && !updateBeta { Text("Updates through Homebrew") }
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
                    .accessibilityLabel(Text("Update"))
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
            Text("Checks GitHub daily for AndroMac and scrcpy. You choose when to install scrcpy.").formNote()
        }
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
}

extension View {
    /// A section footer: one quiet line, leading like System Settings (a grouped form centres or
    /// trails it otherwise).
    func formNote() -> some View {
        self.font(Theme.Font.label)
            .foregroundStyle(Theme.detail)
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

    var body: some View {
        HStack(spacing: Theme.Space.medium) {
            AppIconSquare(systemImage: tab.tileSymbol, tint: tab.tint, size: Theme.Size.headerIcon)
            Text(section.title).font(Theme.Font.pageTitle)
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
            let topTypes = stats.topTypes
            if !topTypes.isEmpty {
                LabeledContent(
                    "Most frequent",
                    value: topTypes.map { "\($0.type) ×\($0.count)" }
                        .joined(separator: ", ")
                )
            }
            Button("Reset counters") { stats.reset() }
        } header: {
            Text("Metrics")
        } footer: {
        }
    }
}

/// A disclosure group whose whole title row opens it, as in System Settings; SwiftUI's own
/// opens only from its chevron on macOS.
struct TitleDisclosure<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: () -> Content
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ title: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        DisclosureGroup(isExpanded: $open) { content() } label: {
            Button {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { open.toggle() }
            } label: {
                Text(title).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

extension Snooze {
    var label: String {
        switch self {
        case .off: String(localized: "Resume alerts")
        case .hour: String(localized: "Mute for 1 Hour")
        case .evening: String(localized: "Mute until 6 PM")
        case .tomorrow: String(localized: "Mute until tomorrow at 8 AM")
        case .indefinite: String(localized: "Mute until turned off")
        }
    }

    static var options: [Self] {
        allCases.filter { ($0 != .off || active) && ($0 != .evening || Calendar.current.component(.hour, from: Date()) < 18) }
    }

    func select() { UserDefaults.standard.set(end().timeIntervalSince1970, forKey: "muteEnd") }
}

private struct PhoneAlerts: View {
    let phone: PairedDevice
    @AppStorage private var mode: String

    init(phone: PairedDevice) {
        self.phone = phone
        _mode = AppStorage(wrappedValue: "default", "alerts." + phone.id)
    }

    var body: some View {
        Picker(AppState.displayName(phone.name) ?? String(localized: "Phone"), selection: $mode) {
            Text("Use shared settings").tag("default")
            Text("Silent banners").tag("silent")
            Text("History only").tag("history")
            Text("Off").tag("off")
        }
    }
}

struct MirrorOptions: View {
    let device: String?
    var compact = false
    @ObservedObject private var mirror = ScreenMirror.shared
    private var q: Scrcpy.Quality { mirror.quality }

    private func field<T>(_ key: WritableKeyPath<Scrcpy.Quality, T>) -> Binding<T> {
        Binding(get: { q[keyPath: key] }, set: { value in
            var next = q
            next[keyPath: key] = value
            next.profile = nil
            mirror.quality = next
        })
    }

    private var profile: Binding<Scrcpy.Resolution?> {
        Binding(get: { q.profile }, set: { value in
            guard let value else { return }
            var next = Scrcpy.Quality(profile: value)
            next.audio = q.audio
            next.source = q.source
            next.screenOff = q.screenOff
            next.awake = q.awake
            next.onTop = q.onTop
            mirror.quality = next
        })
    }

    var body: some View {
        let caps = device.flatMap { mirror.capabilities[$0] }
        let rates = caps?.rates ?? []
        let codecs = caps?.codecs ?? []
        Picker("Quality", selection: profile) {
            Text("Automatic").tag(Scrcpy.Resolution.automatic as Scrcpy.Resolution?)
            Text("Full").tag(Scrcpy.Resolution.native as Scrcpy.Resolution?)
            Text("High").tag(Scrcpy.Resolution.high as Scrcpy.Resolution?)
            Text("Balanced").tag(Scrcpy.Resolution.balanced as Scrcpy.Resolution?)
            Text("Battery saver").tag(Scrcpy.Resolution.battery as Scrcpy.Resolution?)
            if q.profile == nil { Text("Custom").tag(nil as Scrcpy.Resolution?) }
        }
        Picker("Maximum resolution", selection: field(\.size)) {
            Text("Automatic").tag(-1)
            Text("Phone’s native resolution").tag(0)
            ForEach(Array(Set([1024, 1280, 1920, 2560, 3840, q.size].filter { $0 > 0 })).sorted(), id: \.self) { size in
                Text(verbatim: "\(size) px").tag(size)
            }
        }
        if !compact {
            MirrorNumber(label: "Long edge (px)", value: field(\.size), range: 128...16384)
            if q.size == -1 { Text("Up to \(ScreenMirror.displayPixels) px on the long edge").formNote() }
            MirrorNumber(label: "Bit rate (Mb/s)", value: field(\.mbps), range: 1...500)
        } else {
            Picker("Bit rate (Mb/s)", selection: field(\.mbps)) {
                ForEach(Array(Set([2, 4, 8, 12, 16, 24, 32, q.mbps])).sorted(), id: \.self) { rate in
                    Text(verbatim: String(rate)).tag(rate)
                }
            }
        }
        if caps != nil {
            Picker("Frame rate", selection: Binding(get: { rates.contains(q.fps) ? q.fps : 0 },
                                                    set: { field(\.fps).wrappedValue = $0 })) {
                Text("Automatic").tag(0)
                ForEach(rates, id: \.self) { rate in Text(verbatim: "\(rate) FPS").tag(rate) }
            }
            if let first = codecs.first {
                Picker("Video codec", selection: Binding(get: { codecs.contains(q.codec) ? q.codec : first },
                                                        set: { field(\.codec).wrappedValue = $0 })) {
                    ForEach(codecs, id: \.self) { codec in Text(verbatim: codec.uppercased()).tag(codec) }
                }
            }
        } else if !compact {
            Text("Start mirroring to see the phone’s frame rates and codecs.").formNote()
        }
        Toggle("Play the phone's sound on the Mac", isOn: field(\.audio))
        if q.audio {
            Picker("Audio source", selection: field(\.source)) {
                Text("Phone output").tag("output")
                Text("App playback").tag("playback")
                Text("Phone microphone").tag("mic")
            }
        }
        Toggle("Turn off the phone's screen while mirroring", isOn: field(\.screenOff))
        Toggle("Keep the phone awake while charging", isOn: field(\.awake))
        Toggle("Always on top", isOn: field(\.onTop))
    }
}

private struct MirrorNumber: View {
    let label: LocalizedStringKey
    @Binding var value: Int
    let range: ClosedRange<Int>
    @State private var draft = ""
    @FocusState private var editing: Bool

    var body: some View {
        LabeledContent(label) {
            TextField(label, text: $draft, prompt: Text("Custom"))
                .labelsHidden().textFieldStyle(.roundedBorder)
                .frame(width: 90).multilineTextAlignment(.trailing).focused($editing)
                .onChange(of: value, initial: true) { _, number in
                    if !editing { draft = number > 0 ? String(number) : "" }
                }
                .onChange(of: draft) { _, text in
                    if editing, let number = Int(text), range.contains(number), number != value { value = number }
                }
                .onChange(of: editing) { _, active in
                    if !active { draft = value > 0 ? String(value) : "" }
                }
        }
    }
}
