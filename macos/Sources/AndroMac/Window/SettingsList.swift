// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

// MARK: - Settings

struct SettingsList: View {

    @EnvironmentObject private var state: AppState
    @State private var showBatteryInMenuBar = Store.shared.showBatteryInMenuBar
    @AppStorage("colorIcons") private var colorIcons = true
    @AppStorage("fullAlert") private var fullAlert = false
    @State private var lowBatteryAlert = Store.shared.lowBatteryAlert
    @State private var lowBatteryThreshold = Store.shared.lowBatteryThreshold
    @AppStorage("clipboardDays") private var clipboardDays = 0
    @AppStorage("muteEnd") private var muteEnd = 0.0
    @AppStorage("notificationDays") private var notificationDays = 0
    @AppStorage("appNameOnly") private var appNameOnly = false
    @AppStorage("macAppsFirst") private var macAppsFirst = false
    @State private var quietWhileInUse = Store.shared.quietWhileInUse
    @State private var notificationSound = Store.shared.notificationSound
    @State private var alertSound = Store.shared.alertSound
    @State private var bannerMenu = Store.shared.bannerMenu
    @State private var ownNames = Store.shared.ownNames
    @ObservedObject private var summaries = NotificationSummaries.shared
    @State private var alertSounds: [URL] = []
    /// Picked in the main window's sidebar.
    let section: SettingsSection
    @State private var fileAutoAccept = Store.shared.fileAutoAccept
    private let shared = SharedSettings.shared
    @State private var openSharedLinks = Store.shared.openSharedLinks
    @State private var quietInMeetings = Store.shared.quietInMeetings
    @State private var shareFocus = Store.shared.shareFocus
    @ObservedObject private var dnd = DoNotDisturb.shared
    @State private var macControl = Store.shared.macControl
    @State private var macPointer = Store.shared.macPointer
    @ObservedObject private var control = MacControl.shared
    @State private var clipboardAutoSend = Store.shared.clipboardAutoSend
    @State private var clipboardSkipSensitive = Store.shared.clipboardSkipSensitive
    @State private var clipboardPull = Store.shared.clipboardPull
    @State private var language = SettingsList.selectedLanguage
    /// The language this launch started with.
    private static let initialLanguage = selectedLanguage
    @State private var confirmForgetAll = false
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section { SettingsHeader(section: section) }
            switch section {
            case .general: general
            case .devices: devices
            case .live: LiveSettings()
            case .control:
                remote
#if !APPSTORE
                mirroring
                Section { ScrcpySettings() } footer: {
                    Text("Screen mirroring uses scrcpy. Its updates come from GitHub when you install them.").formNote()
                }
#endif
            case .calls: BluetoothCallSettings()
            case .notifications:
                notifications
                focus
            case .clipboard: clipboard
            case .files: files
            case .updates: UpdateSettings()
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

    @ViewBuilder
    private var general: some View {
        Section {
            LaunchAtLoginToggle()
        }

        Section {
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
            if language != Self.initialLanguage {
                Button("Restart") { SettingsList.relaunch() }
            }
        }

        // No header: the first row already says Appearance.
        Section {
            AppearancePicker()
            AccentPicker()
            DockIconPicker()
            Toggle(isOn: $colorIcons) {
                SettingLabel(symbol: "paintpalette", title: String(localized: "Use colored icons"))
            }
        }

        Section("Menu bar panel") {
            PanelLayoutPicker()
            ForEach(PanelPart.allCases, id: \.self) { PanelPartToggle(part: $0) }
        }

        Section("Help & about") {
            LabeledContent {
                Button("Open") { OnboardingWindow.show() }
            } label: {
                SettingLabel(symbol: "hand.wave", title: String(localized: "Setup guide"))
            }
            LabeledContent {
                HStack(spacing: Theme.Space.medium) {
                    QuietButton(String(localized: "Suggest an idea")) { NSWorkspace.shared.open(Release.ideaURL) }
                    QuietButton(String(localized: "Report a problem")) { ReportWindow.show() }
                }
                .fixedSize()
            } label: {
                SettingLabel(symbol: "bubble.left", title: String(localized: "Feedback"),
                             detail: String(localized: "On GitHub, with a report that holds no personal data"))
            }
            LabeledContent {
                QuietButton(String(localized: "Star on GitHub")) { NSWorkspace.shared.open(Release.repositoryURL) }
            } label: {
                // Once the phone app is public on Google Play, a button here opens its page there.
                SettingLabel(symbol: "star", title: String(localized: "Support AndroMac"),
                             detail: String(localized: "A star helps others find it. Rating on Google Play is coming soon."))
            }
            LabeledContent {
                HStack(spacing: Theme.Space.medium) {
                    QuietButton(String(localized: "What’s new")) { WhatsNewWindow.show() }
                    QuietButton(String(localized: "Licenses")) {
                        if let resources = Bundle.main.resourceURL {
                            NSWorkspace.shared.open(resources.appendingPathComponent("Licenses"))
                        }
                    }
                    Link(destination: Release.repositoryURL) {
                        Image("GitHubMark").resizable().frame(width: 14, height: 14)
                    }
                    .foregroundStyle(.secondary)
                    .help("AndroMac on GitHub")
                    .accessibilityLabel("AndroMac on GitHub")
                }
                .fixedSize()
            } label: {
                SettingLabel(symbol: "info.circle", title: String(localized: "Version \(UpdateCheck.currentLabel)"),
                             detail: "© 2026 Anıl Metin · GPLv3")
                    .textSelection(.enabled)
            }
        }
    }

    private var clipboard: some View {
        Section {
            Toggle(isOn: shared.binding(.clipboard)) {
                SettingLabel(symbol: "doc.on.clipboard", title: String(localized: "Sync clipboard"))
            }
            VStack(alignment: .leading, spacing: Theme.Space.tight) {
                SettingLabel(symbol: "paperplane", title: String(localized: "Send to phone"))
                Picker("Send to phone", selection: $clipboardAutoSend) {
                    Text("When I copy").tag(true)
                    Text("Only when I ask").tag(false)
                }
                .labelsHidden()
                .fixedSize()
            }
            .disabled(!shared[.clipboard])
            .onChange(of: clipboardAutoSend) { _, v in
                Store.shared.clipboardAutoSend = v
                Task { await ClipboardWatcher.shared.refresh() }
            }

            Toggle(isOn: $clipboardSkipSensitive) {
                SettingLabel(symbol: "eye.slash", title: String(localized: "Never send sensitive content"))
            }
            .disabled(!shared[.clipboard])
            .onChange(of: clipboardSkipSensitive) { _, v in Store.shared.clipboardSkipSensitive = v }

            Toggle(isOn: $clipboardPull) {
                SettingLabel(symbol: "arrow.down.doc", title: String(localized: "Get the phone’s clipboard when opening the panel"))
            }
            .disabled(!shared[.clipboard])
            .onChange(of: clipboardPull) { _, v in Store.shared.clipboardPull = v }

            Toggle(isOn: $openSharedLinks) {
                SettingLabel(symbol: "safari", title: String(localized: "Open links shared from the phone"),
                             detail: String(localized: "A page you share to this Mac opens in the browser."))
            }
            .disabled(!shared[.clipboard])
            .onChange(of: openSharedLinks) { _, v in Store.shared.openSharedLinks = v }

            Picker(selection: $clipboardDays) {
                Text("Never").tag(0)
                Text("1 day").tag(1)
                Text("7 days").tag(7)
                Text("30 days").tag(30)
            } label: {
                SettingLabel(symbol: "calendar.badge.clock", title: String(localized: "Delete old entries"))
            }
            .onChange(of: clipboardDays) { ClipboardHistory.shared.prune() }
        } footer: {
            // Being straight about the asymmetry is better than a symmetric-looking setting that
            // silently does nothing in one direction.
            Text("To skip confirmation, allow AndroMac to display over other apps on the phone.").formNote()
        }
    }

    private var notifications: some View {
        Section {
            Toggle(isOn: shared.binding(.notifications)) {
                SettingLabel(symbol: "bell", title: String(localized: "Show phone notifications"))
            }
            if shared[.notifications], state.notificationsAuthorized == false {
                LabeledContent {
                    Button("Open Settings") { SystemPermissions.openSettings(.notifications) }
                } label: {
                    SettingLabel(symbol: "hand.raised", title: String(localized: "Notifications are off for AndroMac"),
                                 detail: String(localized: "Allow AndroMac in System Settings"))
                }
            }
            Button { state.follow(.appNotifications) } label: {
                HStack {
                    SettingLabel(symbol: "app.badge", title: String(localized: "App notifications"),
                                 detail: String(localized: "Which apps, and how much of each"))
                    Spacer(minLength: Theme.Space.small)
                    Image(systemName: "chevron.right").font(Theme.Font.label.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            LabeledContent {
                Menu {
                    ForEach(Snooze.options, id: \.self) { option in
                        Button(option.label) { option.select() }
                    }
                } label: {
                    let end = Date(timeIntervalSince1970: muteEnd)
                    if !Snooze.active { Text("Off") }
                    else { Text(end == .distantFuture ? Snooze.indefinite.label : end.formatted()) }
                }.fixedSize()
            } label: {
                SettingLabel(symbol: "moon", title: String(localized: "Mute all notifications"))
            }
            .task(id: muteEnd) {
                let end = Date(timeIntervalSince1970: muteEnd)
                guard end > Date(), end < .distantFuture else { return }
                try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow), tolerance: .seconds(1))
                if !Task.isCancelled && !DemoMode.isOn && !Snooze.active { muteEnd = 0 }
            }
            if Store.shared.pairedDevices.count > 1 {
                ForEach(Store.shared.pairedDevices) { phone in
                    PhoneAlerts(phone: phone).disabled(!shared[.notifications])
                }
            }
            Toggle(isOn: $quietWhileInUse) {
                SettingLabel(symbol: "smartphone", title: String(localized: "Silence alerts while using the phone"),
                             detail: String(localized: "Calls and verification codes still alert you."))
            }
            .disabled(!shared[.notifications])
            .onChange(of: quietWhileInUse) { _, v in Store.shared.quietWhileInUse = v }
            Toggle(isOn: $macAppsFirst) {
                SettingLabel(symbol: "macbook.and.iphone", title: String(localized: "No banner when the Mac app is open"),
                             detail: String(localized: "For WhatsApp, Telegram, Signal, Discord, Slack, Teams and Outlook. The phone’s notification goes to the history. Calls and codes still alert you."))
            }
            .disabled(!shared[.notifications])
            Toggle(isOn: $appNameOnly) {
                SettingLabel(symbol: "eye.slash", title: String(localized: "Show only the app name in banners"),
                             detail: String(localized: "The panel and history still show the whole notification."))
            }
            .disabled(!shared[.notifications])
            if AppBanners.shared.available || DemoMode.isOn {
                Toggle(isOn: $ownNames) {
                    SettingLabel(symbol: "square.stack.3d.up", title: String(localized: "Show each app under its own name"),
                                 detail: String(localized: "Gmail’s notifications come as Gmail, in a group of their own. macOS asks you once for each app."))
                }
                .disabled(!shared[.notifications])
                .onChange(of: ownNames) { _, on in
                    Store.shared.ownNames = on
                    if !on { Task { await AppBanners.shared.clear(forgotten: false) } }
                }
            }
            if NotificationSummaries.available {
                Toggle(isOn: $summaries.on) {
                    SettingLabel(symbol: "text.alignleft", title: String(localized: "Summarize stacked notifications"),
                                 detail: String(localized: "One sentence for each stack in this window. Apple Intelligence writes it on this Mac and can make mistakes."))
                }
                .disabled(!shared[.notifications])
            }
            Picker(selection: $bannerMenu) {
                Text("Most useful action").tag(false)
                Text("Options menu").tag(true)
            } label: {
                SettingLabel(symbol: "hand.tap", title: String(localized: "Button on a banner"),
                             detail: String(localized: "A click on the banner itself shows every action."))
            }
            .disabled(!shared[.notifications] || appNameOnly)
            .onChange(of: bannerMenu) { _, v in Store.shared.bannerMenu = v }
            Toggle(isOn: $notificationSound) {
                SettingLabel(symbol: "speaker.wave.2", title: String(localized: "Play notification sounds"))
            }
            .disabled(!shared[.notifications])
            .onChange(of: notificationSound) { _, v in Store.shared.notificationSound = v }
            Picker(selection: $alertSound) {
                Text("Default sound").tag("")
                Divider()
                ForEach(alertSounds, id: \.self) { Text($0.deletingPathExtension().lastPathComponent).tag($0.lastPathComponent) }
            } label: {
                SettingLabel(symbol: "music.note", title: String(localized: "Notification sound"),
                             detail: String(localized: "Put your own sounds in the Sounds folder of your Library."))
            }
            .disabled(!shared[.notifications] || !notificationSound)
            .onAppear { alertSounds = AlertSound.files }
            .onChange(of: alertSound) { _, v in
                Store.shared.alertSound = v
                AlertSound.preview(v)
            }
            Picker(selection: $notificationDays) {
                Text("Never").tag(0)
                Text("1 day").tag(1)
                Text("7 days").tag(7)
                Text("30 days").tag(30)
            } label: {
                SettingLabel(symbol: "calendar.badge.clock", title: String(localized: "Delete old entries"))
            }
            .onChange(of: notificationDays) { NotificationHistory.shared.prune() }
        }
    }

    private var files: some View {
        Section {
            Toggle(isOn: SharedSettings.shared.binding(.files)) {
                SettingLabel(symbol: "tray.and.arrow.down", title: String(localized: "Receive files"))
            }
            Toggle(isOn: $fileAutoAccept) {
                SettingLabel(symbol: "checkmark.circle", title: String(localized: "Accept files automatically"),
                             detail: String(localized: "From every paired phone, without asking"))
            }
            .disabled(!SharedSettings.shared[.files])
            .onChange(of: fileAutoAccept) { _, v in Store.shared.fileAutoAccept = v }
            ReceiveFolderRow()
        }
    }

    private struct ReceiveFolderRow: View {
        @ObservedObject private var transfer = FileTransfer.shared

        var body: some View {
            LabeledContent {
                Button(transfer.folderPath.isEmpty ? String(localized: "Downloads") : transfer.folderPath) {
                    transfer.chooseFolder()
                }.lineLimit(1).truncationMode(.middle)
                if !transfer.folderPath.isEmpty {
                    Button("Use Downloads") { try? transfer.setFolder(nil) }
                }
            } label: {
                SettingLabel(symbol: "folder", title: String(localized: "Save files to"))
            }
        }
    }

    private var focus: some View {
        Section("Do Not Disturb") {
            Toggle(isOn: $shareFocus) {
                SettingLabel(symbol: "moon", title: String(localized: "Share Do Not Disturb"),
                             detail: DoNotDisturb.followsPhone ? String(localized: "Turn it on here or on the phone, and the other follows")
                                 : String(localized: "When you turn it on here, the phone turns it on too"))
            }
            .onChange(of: shareFocus) { _, v in dnd.turn(v) }
#if !APPSTORE
            .task(id: shareFocus) { await dnd.findShortcut() }
#endif
#if !APPSTORE
            if shareFocus {
                LabeledContent {
                    if dnd.hasShortcut == false { Button("Add Shortcut…") { dnd.addShortcut() } } else if dnd.hasShortcut == true { done }
                } label: {
                    SettingLabel(symbol: "laptopcomputer.and.arrow.down", title: String(localized: "The phone turns it on here"),
                                 detail: dnd.hasShortcut == false ? String(localized: "macOS leaves this to a shortcut. Click Add Shortcut in the window that opens") : nil)
                }
                LabeledContent {
                    if !dnd.canRead { Button("Allow…") { dnd.askToRead() } } else if phoneMaySilence { done }
                } label: {
                    SettingLabel(symbol: "smartphone", title: String(localized: "This Mac turns it on there"),
                                 detail: !dnd.canRead ? String(localized: "AndroMac may see whether a Focus is on, not which one")
                                    : phoneMaySilence ? nil : String(localized: "Allow Do Not Disturb access on the phone: AndroMac → Settings → Permissions"))
                }
            }
#endif
            Toggle(isOn: $quietInMeetings) {
                SettingLabel(symbol: "bell.slash", title: String(localized: "Silence the phone during calls on this Mac"),
                             detail: String(localized: "While an app on this Mac uses a microphone. The ringer goes back afterwards."))
            }
            .onChange(of: quietInMeetings) { _, v in
                Store.shared.quietInMeetings = v
                MeetingQuiet.shared.refresh()
            }
        }
        // Back from the Shortcuts app or System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            dnd.refresh()
#if !APPSTORE
            Task { await dnd.findShortcut() }
#endif
        }
    }

    private var done: some View { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel(Text("Ready")) }
    private var phoneMaySilence: Bool { state.focusedDevice?.controls.system?.canSilence != false }

#if !APPSTORE
    private var mirroring: some View { MirrorOptions(device: state.focusedDevice?.id) }
#endif

    @ViewBuilder
    private var devices: some View {
        if !Store.shared.isPaired { phoneApp }
        // One section per pairing, so several phones are as visible here as in the panel, each
        // with its own switch. Trust is per device, so removing it is per device too; "Forget all"
        // is the old single-phone Unpair, kept for the case where you are handing the Mac on.
        ForEach(Store.shared.pairedDevices) { device in
            Section {
                LabeledContent {
                    HStack(spacing: Theme.Space.small) {
                        Button("Forget…", role: .destructive) {
                            DeviceCard.confirmForget(device, title: DeviceCard.name(device, nil))
                        }
                        // As the ⓘ beside each device in Bluetooth settings.
                        IconButton(symbol: "info.circle", label: String(localized: "About this phone")) { state.showPhone(device.id) }
                    }
                } label: {
                    TimelineView(.everyMinute) { context in
                        SettingLabel(symbol: "smartphone",
                                     title: AppState.displayName(device.name) ?? String(localized: "Phone"),
                                     detail: deviceDetail(device, now: context.date))
                    }
                    // What tells two phones of the same model apart, for whoever needs it.
                    .help([device.lastAddress, device.shortFingerprint].compactMap { $0 }.joined(separator: " · "))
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
                            Button("Forget all devices", role: .destructive) { AppState.forgetAllPhones() }
                        } message: {
                            Text("Every phone has to pair again. The notification and clipboard histories are cleared.")
                        }
                }
            } footer: {
                if Store.shared.pairedDevices.count > 1 { Text("While several phones are paired, the main switches are not synced.").formNote() }
            }
        }

        if Store.shared.sharesSettings {
            Section {
                Toggle(isOn: shared.binding(.autoConnect)) {
                    SettingLabel(symbol: "arrow.triangle.2.circlepath", title: String(localized: "Connect automatically"),
                                 detail: shared[.autoConnect] ? String(localized: "The phone connects whenever this Mac is in reach")
                                    : String(localized: "The phone connects only when you click Connect"))
                }
            }
        }

        Section("Battery") {
            Toggle(isOn: shared.binding(.battery)) {
                SettingLabel(symbol: "battery.75percent", title: String(localized: "Show the phone’s battery"))
            }
            Toggle(isOn: $showBatteryInMenuBar) {
                SettingLabel(symbol: "battery.75percent", title: String(localized: "Show phone battery in the menu bar"))
            }
            .disabled(!shared[.battery])
            .onChange(of: showBatteryInMenuBar) { _, v in
                state.showBatteryInMenuBar = v
            }
            Toggle(isOn: $fullAlert) {
                SettingLabel(symbol: "battery.100percent.bolt", title: String(localized: "Alert me when fully charged"))
            }
            .disabled(!shared[.battery])
            Toggle(isOn: $lowBatteryAlert) {
                SettingLabel(symbol: "battery.25percent", title: String(localized: "Alert me on low battery"))
            }
            .disabled(!shared[.battery])
            .onChange(of: lowBatteryAlert) { _, v in Store.shared.lowBatteryAlert = v }
            Picker(selection: $lowBatteryThreshold) {
                ForEach([10, 15, 20, 30], id: \.self) { Text("\($0)%").tag($0) }
            } label: {
                SettingLabel(symbol: "gauge.with.dots.needle.33percent", title: String(localized: "Alert at"))
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .disabled(!shared[.battery] || !lowBatteryAlert)
            .onChange(of: lowBatteryThreshold) { _, v in Store.shared.lowBatteryThreshold = v }
        }

        if Store.shared.isPaired {
            AwaySettings()
            phoneApp
        }
    }

#if APPSTORE
    private static let volumeTitle = String(localized: "Volume and music")
    private static let volumeDetail = String(localized: "Paired phones can change this Mac’s volume and control its music")
#else
    private static let volumeTitle = String(localized: "Volume and display")
    private static let volumeDetail = String(localized: "Paired phones can change this Mac’s volume, turn its display off and lock it.")
#endif

    private var remote: some View {
        Section {
            Toggle(isOn: $macControl) {
                SettingLabel(symbol: "speaker.wave.2", title: Self.volumeTitle,
                             detail: Self.volumeDetail)
            }
            .onChange(of: macControl) { _, v in Store.shared.macControl = v; control.refresh() }
#if !APPSTORE
            Toggle(isOn: $macPointer) {
                SettingLabel(symbol: "hand.point.up.left", title: String(localized: "Trackpad and keyboard"),
                             detail: String(localized: "Paired phones can move the pointer, click and type here. Turn it on only for phones you alone use."))
            }
            .disabled(!macControl)
            .onChange(of: macPointer) { _, v in
                Store.shared.macPointer = v
                if v { control.allow() }
                control.refresh()
            }
            if macControl, macPointer, !control.trusted {
                ControlAccess(isMissed: true)
            }
#endif
            if macControl { PlayerAccess() }
        } header: {
            Text("Control from the phone")
        } footer: {
            Text("On the phone, open AndroMac and tap Mac at the bottom.").formNote()
        }
    }

    /// First on the page until a phone is paired, last after that.
    private var phoneApp: some View {
        // The APK has to get onto the phone somehow, and typing a GitHub URL on a phone keyboard
        // is the worst part of setting this up. The code is drawn locally from a constant; it
        // fetches nothing and works with the update check switched off.
        Section {
            LabeledContent {
                QRCode(Release.phoneAppURL)
            } label: {
                SettingLabel(symbol: "qrcode", title: String(localized: "Get the app on the phone"), detail: String(localized: "Scan with the phone’s camera to download it"))
            }
        } footer: {
            Text("If a Samsung refuses the file, turn off Auto Blocker in its Settings → Security and privacy, install, then turn it on again.").formNote()
        }
    }

    /// The macOS grants, the same live list as the welcome window's. Android's own grants are not
    /// repeated here: the phone is where they are changed.
    @ViewBuilder
    private var permissions: some View {
        Section {
            PermissionList()
        } header: {
            Text("Permissions")
        } footer: {
            Text("On the phone, open AndroMac → Settings → Permissions.").formNote()
        }
        .onAppear { SystemPermissions.shared.refresh() }
        Section {
            LabeledContent {
                Button("Open") {
                    NSWorkspace.shared.open(Release.privacyURL(language: Bundle.main.preferredLocalizations.first ?? "en"))
                }
            } label: {
                SettingLabel(symbol: "hand.raised", title: String(localized: "Privacy policy"))
            }
        }
    }

    /// Said once, here, at the top of Privacy: it used to appear on the panel, in the footer and
    /// twice in Advanced, which is three times more often than anyone needs to read it.
    private var encryption: some View {
        Section {
            SettingLabel(symbol: "lock.shield",
                         title: String(localized: "End-to-end encrypted"),
                         detail: String(localized: "What you sync is encrypted. Only your phone and this Mac can read it."))
        } footer: {
            Text("Forgetting all phones clears notification and clipboard history on this Mac.").formNote()
        }
    }

    /// What a bug report or a curious user asks for, and nobody changes day to day.
    @ViewBuilder
    private var advanced: some View {
        Section {
            LabeledContent {
                Text(Store.shared.deviceName).textSelection(.enabled)
            } label: {
                SettingLabel(symbol: MacShape.current.symbol, title: String(localized: "This Mac"))
            }
            LabeledContent {
                Text(NetworkInfo.localIPv4() ?? String(localized: "no local network")).textSelection(.enabled)
            } label: {
                SettingLabel(symbol: "wifi", title: String(localized: "This Mac’s address"))
            }
            LabeledContent {
                Button("Open Local Network settings") { SystemPermissions.openSettings(.localNetwork) }
            } label: {
                SettingLabel(symbol: "network", title: String(localized: "Local Network"))
            }
        } header: {
            Text("Network")
        } footer: {
            Text("For VPN addresses, see Settings → Phones → Away from home.").formNote()
        }

        MetricsSection()

        Section {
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
                    Text("Erases the paired phones, the notification and clipboard histories, their pictures, the app icons and all settings. Every phone has to pair again.")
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
        if state.devices.contains(where: { $0.id == device.id }) {
            parts = [String(localized: "Connected")]
        } else {
            parts = [String(localized: "Offline"),
                     device.lastSeen.map { String(localized: "last seen \(RelativeTime.string($0, now: now))") }]
        }
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    /// System language or an explicit choice: reading the global domain returns the system's own
    /// list (such as "tr-TR"), which meant the "System" option never appeared selected.
    private static var selectedLanguage: String {
        let domain = UserDefaults.standard
            .persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        guard let chosen = domain["AppleLanguages"] as? [String], !chosen.isEmpty else { return "" }
        // System Settings › Language & Region writes the same key, there with a region: "tr-TR".
        return Bundle.preferredLocalizations(from: languages, forPreferences: chosen).first ?? ""
    }

    private static var languages: [String] {
        Bundle.main.localizations.filter { $0 != "Base" }.sorted()
    }

    /// The language's own endonym ("English", "Deutsch"); the code itself if the system does not know it.
    private static func languageName(_ code: String) -> String {
        let locale = Locale(identifier: code)
        return (locale.localizedString(forIdentifier: code) ?? code).capitalized(with: locale)
    }

    /// The new copy starts once this one has exited; SingleInstance would turn it away before.
    private static func relaunch() {
#if APPSTORE
        // No shell in the sandbox to wait for this copy to end: the new one is asked for as it goes.
        let new = NSWorkspace.OpenConfiguration()
        new.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: new) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
#else
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; open \"$2\"",
                          "relaunch", String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath]
        try? task.run()
        NSApp.terminate(nil)
#endif
    }
}

#if !APPSTORE
private struct UpdateSettings: View {
    @ObservedObject private var updates = UpdateCheck.shared
    @ObservedObject private var updater = Updater.shared
    /// Days between two checks, 0 for none.
    @State private var updateDays = Store.shared.updateCheck ? Store.shared.updateDays : 0
    @State private var updateAutoInstall = Store.shared.updateAutoInstall
    @State private var updateBeta = Store.shared.updateBeta

    /// Laid out as System Settings → Software Update: what runs and what is new first, the
    /// automatic switches under it.
    var body: some View {
        Section {
            LabeledContent {
                HStack(spacing: Theme.Space.medium) {
                    QuietButton(String(localized: "Check now")) { Task { await updates.checkNow(manual: true) } }
                        .disabled(updates.checking || updater.phase.busy)
                    if let release = updates.available {
                        if !Updater.canInstall(release) {
                            Button(String(localized: "Open the release page")) {
                                NSWorkspace.shared.open(release.url)
                            }
                        } else {
                            Button(installFailed ? String(localized: "Try again") : String(localized: "Install \(release.displayName)")) {
                                if updater.readyLabel == release.label || installFailed {
                                    Task { await updater.install(release) }
                                } else {
                                    UpdateWindow.show(release)
                                }
                            }
                            .keyboardShortcut(.defaultAction)
                            .disabled(updater.phase.busy)
                        }
                    }
                }
                .fixedSize()
            } label: {
                SettingLabel(symbol: updates.available == nil ? "arrow.triangle.2.circlepath" : "arrow.down.circle",
                             title: String(localized: "Status"), detail: updateStatus)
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
        }

        Section {
            Picker(selection: $updateDays) {
                Text("Every day").tag(1)
                Text("Every week").tag(7)
                Text("Every month").tag(30)
                Divider()
                Text("Never").tag(0)
            } label: {
                SettingLabel(symbol: "arrow.triangle.2.circlepath", title: String(localized: "Check for updates"))
            }
            .onChange(of: updateDays) { _, v in
                Store.shared.updateCheck = v > 0
                guard v > 0 else { return }
                Store.shared.updateDays = v
                updates.checkIfDue()
            }
            Toggle(isOn: $updateAutoInstall) {
                // Homebrew only ever carries stable releases.
                SettingLabel(symbol: "square.and.arrow.down", title: String(localized: "Install updates automatically"),
                             detail: Updater.homebrew != nil && !updateBeta ? String(localized: "Updates through Homebrew") : nil)
            }
            .onChange(of: updateAutoInstall) { _, v in
                Store.shared.updateAutoInstall = v
                if !v { updater.cancelWaiting() }
                else if let release = updates.available, release.label != Store.shared.updateSkipped { updater.installWhenIdle(release) }
            }
            Toggle(isOn: $updateBeta) {
                SettingLabel(symbol: "flask", title: String(localized: "Beta versions"),
                             detail: String(localized: "Come out before a release, and may have bugs. Connected phones switch too."))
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
        }
    }

    /// What the installer is doing, or why it stopped. Nil while it has nothing to say.
    private var installStatus: String? {
        switch updater.phase {
        case .idle:
            guard updater.readyLabel != nil, updateAutoInstall else { return nil }
            return String(localized: "Ready to install. AndroMac updates and restarts when you are not using it.")
        case .downloading(let percent): return String(localized: "Downloading… \(percent)%")
        case .verifying: return String(localized: "Checking the download…")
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
            return String(localized: "\(release.displayName) available · checked \(ago)")
        }
        return String(localized: "Up to date · checked \(ago)")
    }
}
#else
private struct UpdateSettings: View { var body: some View { EmptyView() } }
#endif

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

/// A topic has one place: what belongs to a list (calls, notifications, clipboard, files) opens beside
/// it, the rest are pages of the sidebar, in the phone app's order.
enum SettingsSection: String, CaseIterable, Identifiable {
    case devices, control, live, general, updates, privacy, advanced
    case calls, notifications, clipboard, files

    var id: String { rawValue }

    /// The sidebar's groups: the phones and what is done with them, then the app itself.
#if APPSTORE
    static let sidebar: [[Self]] = [[.devices, .control, .live], [.general, .privacy, .advanced]]
#else
    static let sidebar: [[Self]] = [[.devices, .control, .live], [.general, .updates, .privacy, .advanced]]
#endif

    var title: LocalizedStringKey {
        switch self {
        case .general: return "General"
        case .devices: return "Phones"
#if APPSTORE
        case .control: return "Mac control"
#else
        case .control: return "Screen & control"
#endif
        case .live: return "Live Activities"
        case .calls: return "Calls"
        case .updates: return "Updates"
        case .privacy: return "Privacy & permissions"
        case .advanced: return "Advanced"
        case .notifications: return "Notifications"
        case .clipboard: return "Clipboard"
        case .files: return "Files"
        }
    }

    var note: LocalizedStringKey {
        switch self {
        case .general: return "How AndroMac looks and starts on this Mac"
        case .devices: return "The phones paired with this Mac, at home and away"
#if APPSTORE
        case .control: return "What the phone may change on this Mac"
#else
        case .control: return "See the phone’s screen here, or control this Mac from it"
#endif
        case .live: return "Timers, routes and deliveries from the phone"
        case .calls: return "Answer the phone’s calls and start new ones here"
        case .updates: return "Keep AndroMac up to date"
        case .privacy: return "How the connection is protected and what macOS allows"
        case .advanced: return "For testing, and for when something goes wrong"
        case .notifications: return "Which notifications come here, and how"
        case .clipboard: return "What is copied between the phone and this Mac"
        case .files: return "How files from the phone arrive here"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .devices: return "smartphone"
        case .control: return "rectangle.on.rectangle"
        case .live: return "timer"
        case .calls: return "phone"
        case .updates: return "arrow.down.circle"
        case .privacy: return "checkmark.shield"
        case .advanced: return "slider.horizontal.3"
        case .notifications: return "bell.badge"
        case .clipboard: return "clipboard"
        case .files: return "folder"
        }
    }
}

/// The top of every settings page, as System Settings heads Wi-Fi or Notifications: the sidebar
/// row's icon square, the page's name and a line on what it holds.
private struct SettingsHeader: View {
    let section: SettingsSection

    private var tab: MainWindow.Tab { .setting(section) }

    /// Which way it goes, for a page about something the two devices do together.
    private var picture: (scene: FeatureArt.Scene, way: FeatureArt.Way)? {
        switch section {
        case .notifications: (.banner, .toMac)
        case .live: (.live, .toMac)
        case .calls: (.call, .toMac)
#if APPSTORE
        case .control: (.pointer, .toMac)
#else
        case .control: (.window, .toMac)
#endif
        case .clipboard, .files: (.thing, .both)
        default: nil
        }
    }

    var body: some View {
        VStack(spacing: Theme.Space.medium) {
            line
            if let picture {
                FeatureArt(symbol: tab.tileSymbol, tint: tab.tint, scene: picture.scene, way: picture.way).id(section).padding(.bottom, Theme.Space.tight)
            }
        }
    }

    private var line: some View {
        HStack(spacing: Theme.Space.medium) {
            AppIconSquare(systemImage: tab.tileSymbol, tint: tab.tint, size: Theme.Size.headerIcon)
            VStack(alignment: .leading, spacing: 2) {
                Text(section.title).font(Theme.Font.heading)
                Text(section.note).font(Theme.Font.label).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Theme.Space.tight)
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
            row("bubble.left.and.bubble.right", String(localized: "Link messages"),
                String(localized: "\(stats.sent) sent · \(stats.received) received"))
            row("speedometer", String(localized: "Messages / hour"), String(format: "%.1f", stats.messagesPerHour))
            row("arrow.up.arrow.down", String(localized: "Traffic"), stats.formattedBytes())
            row("arrow.clockwise", String(localized: "Reconnects"), "\(stats.reconnects)")
            let topTypes = stats.topTypes
            if !topTypes.isEmpty {
                row("list.number", String(localized: "Most frequent"),
                    topTypes.map { "\($0.type) ×\($0.count)" }.joined(separator: ", "))
            }
            Button("Reset counters") { stats.reset() }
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

/// A disclosure group whose whole title row opens it, as in System Settings; SwiftUI's own
/// opens only from its chevron on macOS.
struct TitleDisclosure<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: () -> Content
    @State private var open = DemoMode.panelOpen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ title: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            // A row without a control beside it would be centred in here.
            VStack(alignment: .leading, spacing: Theme.Space.medium) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, Theme.Space.small)
        } label: {
            Button {
                withAnimation(reduceMotion ? nil : Theme.Motion.unfold) { open.toggle() }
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

    /// "Notifications muted until 18:00", nil while they are not.
    static var status: String? {
        guard active else { return nil }
        let end = Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: "muteEnd"))
        if end > Date().addingTimeInterval(366 * 86_400) { return String(localized: "Notifications muted") }
        let time = end.formatted(date: Calendar.current.isDateInToday(end) ? .omitted : .abbreviated, time: .shortened)
        return String(localized: "Notifications muted until \(time)")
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
        Picker(selection: $mode) {
            Text("Shared settings").tag("default")
            Text("Silent banners").tag("silent")
            Text("History only").tag("history")
            Text("Off").tag("off")
        } label: {
            SettingLabel(symbol: "smartphone", title: AppState.displayName(phone.name) ?? String(localized: "Phone"))
        }
        .onChange(of: mode) { LiveActivities.shared.switched() }
    }
}

#if !APPSTORE
struct MirrorOptions: View {
    let device: String?
    var compact = false

    /// Row icons as on every settings page; the phone card's menu stays text only.
    @ViewBuilder
    private func label(_ symbol: String, _ title: String.LocalizationValue) -> some View {
        if compact { Text(String(localized: title)) } else { SettingLabel(symbol: symbol, title: String(localized: title)) }
    }
    @ObservedObject private var mirror = ScreenMirror.shared
    @State private var check = Store.shared.mirrorCheck
    private var q: Scrcpy.Quality { mirror.quality }

    private func field<T>(_ key: WritableKeyPath<Scrcpy.Quality, T>) -> Binding<T> {
        Binding(get: { q[keyPath: key] }, set: { value in
            var next = q
            next[keyPath: key] = value
            if !next.samePicture(as: q) { next.profile = nil }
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
            next.hardwareKeyboard = q.hardwareKeyboard
            mirror.quality = next
        })
    }

    var body: some View {
        if compact {
            picture
            Divider()
            sound
            Divider()
            window
            keyboard
        } else {
            Section {
                picture
            } header: {
                Text("Screen mirroring")
            } footer: {
                VStack(alignment: .leading, spacing: Theme.Space.tight) {
                    if device.flatMap({ mirror.capabilities[$0] }) == nil {
                        Text("Start mirroring to see the phone’s frame rates and codecs.").formNote()
                    }
                    Text("Uses Wireless debugging or a USB cable. Turn Wireless debugging off on the phone when you no longer need it.").formNote()
                }
            }
            Section("Sound") { sound }
            Section("Phone and window") { window }
            Section {
                keyboard
            } header: {
                Text("Keyboard")
            } footer: {
                Text("Turn this on if letters such as ş, ğ or ı do not arrive. The phone’s physical keyboard layout must match this Mac’s.").formNote()
            }
            // scrcpy takes left ⌘ as well, but its window's own menu hides on ⌘H and closes on ⌘W.
            Section {
                LabeledContent { Text(verbatim: "⌥H") } label: { label("house", "Home") }
                LabeledContent { Text("⌥B or right click") } label: { label("chevron.backward", "Back") }
                LabeledContent { Text(verbatim: "⌥S") } label: { label("square.stack", "Recent apps") }
                LabeledContent { Text(verbatim: "⌥F") } label: { label("arrow.up.left.and.arrow.down.right", "Full screen") }
            } header: {
                Text("Shortcuts")
            } footer: {
                Text("Use the left ⌥ key. It also works with G for actual size, W to fit the window and R to rotate.").formNote()
            }
        }
    }

    @ViewBuilder
    private var picture: some View {
        let caps = device.flatMap { mirror.capabilities[$0] }
        let rates = caps?.rates ?? []
        let codecs = caps?.codecs ?? []
        Picker(selection: profile) {
            Text("Automatic").tag(Scrcpy.Resolution.automatic as Scrcpy.Resolution?)
            Text("Full").tag(Scrcpy.Resolution.native as Scrcpy.Resolution?)
            Text("High").tag(Scrcpy.Resolution.high as Scrcpy.Resolution?)
            Text("Balanced").tag(Scrcpy.Resolution.balanced as Scrcpy.Resolution?)
            Text("Battery saver").tag(Scrcpy.Resolution.battery as Scrcpy.Resolution?)
            if q.profile == nil { Text("Custom").tag(nil as Scrcpy.Resolution?) }
        } label: { label("dial.medium", "Quality") }
        Picker(selection: field(\.size)) {
            Text("Automatic").tag(-1)
            Text("Phone’s native resolution").tag(0)
            ForEach(Array(Set([1024, 1280, 1920, 2560, 3840, q.size].filter { $0 > 0 })).sorted(), id: \.self) { size in
                Text(verbatim: "\(size) px").tag(size)
            }
        } label: { label("aspectratio", "Maximum resolution") }
        if caps != nil {
            Picker(selection: Binding(get: { rates.contains(q.fps) ? q.fps : 0 },
                                                    set: { field(\.fps).wrappedValue = $0 })) {
                Text("Automatic").tag(0)
                ForEach(rates, id: \.self) { rate in Text(verbatim: "\(rate) FPS").tag(rate) }
            } label: { label("film", "Frame rate") }
            if let first = codecs.first {
                Picker(selection: Binding(get: { codecs.contains(q.codec) ? q.codec : first },
                                                        set: { field(\.codec).wrappedValue = $0 })) {
                    ForEach(codecs, id: \.self) { codec in Text(verbatim: codec.uppercased()).tag(codec) }
                } label: { label("cpu", "Video codec") }
            }
        }
        if compact {
            Picker(selection: field(\.mbps)) {
                ForEach(Array(Set([2, 4, 8, 12, 16, 24, 32, q.mbps])).sorted(), id: \.self) { rate in
                    Text(verbatim: String(rate)).tag(rate)
                }
            } label: { label("speedometer", "Bit rate (Mb/s)") }
        } else {
            TitleDisclosure("Custom values") {
                MirrorNumber(symbol: "arrow.left.and.right", label: "Long edge (px)", value: field(\.size), range: 128...16384)
                MirrorNumber(symbol: "speedometer", label: "Bit rate (Mb/s)", value: field(\.mbps), range: 1...500)
                if q.size == -1 { Text("Up to \(ScreenMirror.displayPixels) px on the long edge").formNote() }
            }
        }
    }

    @ViewBuilder
    private var sound: some View {
        Toggle(isOn: field(\.audio)) { label("speaker.wave.2", "Play the phone’s sound on the Mac") }
        Picker(selection: field(\.source)) {
            Text("Phone output").tag("output")
            Text("App playback").tag("playback")
            Text("Phone microphone").tag("mic")
        } label: { label("mic", "Audio source") }
        .disabled(!q.audio)
    }

    @ViewBuilder
    private var window: some View {
        Toggle(isOn: field(\.screenOff)) { label("rectangle.portrait.slash", "Turn off the phone’s screen while mirroring") }
        Toggle(isOn: field(\.awake)) { label("powerplug", "Keep the phone awake while charging") }
        Toggle(isOn: field(\.onTop)) { label("pin", "Always on top") }
        if !compact {
            if let phone = AppState.shared.devices.first(where: { $0.id == device }), let on = phone.controls.system?.debuggingSwitch {
                PhoneGrant(label: SettingLabel(symbol: "arrow.clockwise", title: String(localized: "Turn on Wireless debugging by itself"),
                                               detail: String(localized: "The phone forgets it when it restarts. AndroMac turns it on again there when you open its screen here.")),
                           on: on) { await mirror.letTurnOnDebugging($0, on: phone) }
            }
            Picker(selection: $check) {
                Text("After a long break").tag(Scrcpy.Check.afterBreak)
                Text("Every time").tag(Scrcpy.Check.always)
                Text("Never").tag(Scrcpy.Check.never)
            } label: {
                SettingLabel(symbol: "touchid", title: String(localized: "Ask for Touch ID or password"),
                             detail: String(localized: "Before the phone’s screen or an app opens here. A long break is four hours in which you did not unlock this Mac or the phone."))
            }
            .onChange(of: check) { old, new in
                guard new != Store.shared.mirrorCheck else { return }
                Task {
                    if await mirror.mayChange(from: old, to: new) { Store.shared.mirrorCheck = new } else { check = old }
                }
            }
        }
    }

    private var keyboard: some View {
        Toggle(isOn: Binding(get: { q.hardwareKeyboard == true }, set: { field(\.hardwareKeyboard).wrappedValue = $0 })) {
            label("keyboard", "Type with the phone’s keyboard layout")
        }
    }
}
#endif

private struct MirrorNumber: View {
    let symbol: String
    let label: LocalizedStringResource
    @Binding var value: Int
    let range: ClosedRange<Int>
    @State private var draft = ""
    @FocusState private var editing: Bool

    var body: some View {
        LabeledContent {
            TextField(String(localized: label), text: $draft, prompt: Text("Custom"))
                .labelsHidden().textFieldStyle(.roundedBorder)
                .frame(width: 90).multilineTextAlignment(.trailing).focused($editing)
                .onChange(of: value, initial: true) { _, number in
                    if !editing { draft = number > 0 ? String(number) : "" }
                }
                // Once it is typed: each digit on the way restarted the mirroring window.
                .onSubmit(commit)
                .onChange(of: editing) { _, active in if !active { commit() } }
                .onDisappear(perform: commit)
        } label: {
            SettingLabel(symbol: symbol, title: String(localized: label))
        }
    }

    private func commit() {
        if let typed = Int(draft) {
            let number = min(max(typed, range.lowerBound), range.upperBound)
            if number != value { value = number }
        }
        draft = value > 0 ? String(value) : ""
    }
}

/// Here and on the setup's own page. macOS may refuse, and says why.
struct LaunchAtLoginToggle: View {
    @State private var launchAtLogin = Store.shared.launchAtLogin
    @State private var launchError: String?

    var body: some View {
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
        // It may have been changed in System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in launchAtLogin = Store.shared.launchAtLogin }
        if let launchError {
            Text(launchError)
                .font(Theme.Font.label)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Here and on the setup's own page.
struct RemoteAccessToggle: View {
    var body: some View {
        Toggle(isOn: SharedSettings.shared.binding(.remote)) {
            SettingLabel(symbol: "globe", title: String(localized: "Reach this Mac from anywhere"),
                         detail: String(localized: "On mobile data or another Wi-Fi. After turning it on, let the phone connect once at home."))
        }
    }
}

/// Using AndroMac outside the home network: the steps, what Tailscale itself can get in the way
/// with, and the address to type on the phone when nothing else helps.
private struct AwaySettings: View {
    /// The address that was just copied, for its check mark.
    @State private var copiedEndpoint: String?
    @EnvironmentObject private var state: AppState
    @State private var stayAwake = Store.shared.stayAwake

    /// Tailscale's two Mac builds, its own site's and the App Store's.
    private var tailscale: URL? {
        ["io.tailscale.ipn.macsys", "io.tailscale.ipn.macos"].lazy
            .compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first
    }

    var body: some View {
        let vpn = NetworkInfo.vpnAddress(), tailscale = tailscale
        Section {
            if #available(macOS 14.5, *) {
                RemoteAccessToggle()
            }
            Toggle(isOn: $stayAwake) {
                SettingLabel(symbol: "cup.and.saucer", title: String(localized: "Keep this Mac awake on power"),
                             detail: String(localized: "A sleeping Mac cannot be reached. The display still turns off, and closing the lid still puts it to sleep."))
            }
            .onChange(of: stayAwake) { _, on in
                Store.shared.stayAwake = on
                StayAwake.apply()
            }
            if #available(macOS 14.5, *) {
                TitleDisclosure("How the built-in connection works") {
                    SettingLabel(symbol: "lock", title: String(localized: "Encrypted from end to end"),
                                 detail: String(localized: "The keys are only on this Mac and the phone. A phone that is not paired is turned away."))
                    SettingLabel(symbol: "arrow.left.arrow.right", title: String(localized: "Directly when it can"),
                                 detail: String(localized: "The two devices look for a direct way to each other. If there is none, the encrypted data passes through one of iroh’s servers."))
                    SettingLabel(symbol: "eye.slash", title: String(localized: "What that server sees"),
                                 detail: String(localized: "Both internet addresses, and when and how much is sent. Never the content."))
                    LabeledContent {
                        Button("Website") { open("https://www.iroh.computer") }
                    } label: {
                        SettingLabel(symbol: "heart", title: String(localized: "Thanks to iroh"),
                                     detail: String(localized: "The open source project that makes this connection"))
                    }
                }
            }
            // Folded: the switch above is enough for most.
            TitleDisclosure("Tailscale or another VPN") {
                SettingLabel(symbol: "questionmark.circle", title: String(localized: "When to choose this"),
                             detail: String(localized: "If you already use Tailscale, or this Mac has a macOS older than 14.5. With both ways on, the phone tries the VPN first."))
                LabeledContent {
                    if vpn == nil {
                        // The first start of Tailscale raises macOS's own questions for its extension and VPN.
                        if let tailscale {
                            Button("Open Tailscale") { NSWorkspace.shared.openApplication(at: tailscale, configuration: .init()) }
                        } else {
                            Button("Get Tailscale…") { open("https://tailscale.com/download/mac") }
                        }
                    }
                } label: {
                    step(1, done: vpn != nil, String(localized: "Turn on a VPN on this Mac and the phone"),
                         vpn.map { String(localized: "On at this Mac: \($0)") }
                             ?? (tailscale == nil
                                 ? String(localized: "Install Tailscale on both and sign in with the same account. Another VPN of your own works too.")
                                 : String(localized: "Turn Tailscale on here and on the phone, with the same account. Allow what macOS asks for the first time.")))
                }
                step(2, done: vpn != nil && !state.devices.isEmpty, String(localized: "Connect once with the VPN on"),
                     String(localized: "At home, on the same Wi-Fi. The phone learns this Mac’s VPN address by itself."))
            }
            // A new Tailscale account needs none of this.
            TitleDisclosure("If the VPN does not connect") {
                LabeledContent {
                    if tailscale != nil { Button("Open its settings") { open("tailscale://navigate/settings") } }
                } label: {
                    SettingLabel(symbol: "arrow.down.left.circle", title: String(localized: "Let this Mac take connections"),
                                 detail: String(localized: "In Tailscale’s settings on this Mac, “Allow incoming connections” must be on. It is on by default."))
                }
                SettingLabel(symbol: "smartphone", title: String(localized: "Keep AndroMac inside the VPN"),
                             detail: String(localized: "On the phone, AndroMac must not be selected under Tailscale → App-based split tunneling."))
                LabeledContent {
                    Button("Open Machines") { open("https://console.tailscale.com/admin/machines") }
                } label: {
                    SettingLabel(symbol: "key", title: String(localized: "Stay signed in"),
                                 detail: String(localized: "Tailscale signs devices out after a while. Choose Disable Key Expiry for this Mac on its Machines page, or it drops off while you are away."))
                }
                if !state.macEndpoints.isEmpty {
                    SettingLabel(symbol: "keyboard", title: String(localized: "Enter the address by hand"),
                                 detail: String(localized: "On the phone, under Settings → Advanced → Mac’s address. Use the VPN address."))
                    ForEach(state.macEndpoints, id: \.self) { endpoint in
                        LabeledContent {
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(endpoint, forType: .string)
                                copiedEndpoint = endpoint
                                Task {
                                    try? await Task.sleep(for: .seconds(1.5))
                                    if copiedEndpoint == endpoint { copiedEndpoint = nil }
                                }
                            } label: {
                                Label("Copy address", systemImage: copiedEndpoint == endpoint ? "checkmark" : "doc.on.doc").labelStyle(.iconOnly)
                            }
                            .help("Copy address")
                        } label: {
                            Text(endpoint).monospaced().textSelection(.enabled).padding(.leading, 22 + Theme.Space.small)
                        }
                    }
                }
            }
        } header: {
            Text("Away from home")
        }
    }

    private func step(_ number: Int, done: Bool, _ title: String, _ detail: String) -> some View {
        SettingLabel(symbol: done ? "checkmark.circle.fill" : "\(number).circle.fill", title: title, detail: detail,
                     tone: done ? .green : .accentColor)
            .accessibilityElement(children: .combine)
            .accessibilityValue(done ? Text("Done") : Text(verbatim: ""))
    }

    private func open(_ page: String) { NSWorkspace.shared.open(URL(string: page)!) }
}

/// The phone's timers, routes and deliveries: whether they show, where, and from which apps.
private struct LiveSettings: View {
    private let live = LiveActivities.shared
    private let shared = SharedSettings.shared

    var body: some View {
        @Bindable var live = live
        Section {
            Toggle(isOn: shared.binding(.live)) {
                SettingLabel(symbol: "timer", title: String(localized: "Show the phone’s Live Activities"),
                             detail: String(localized: "Timers, recordings, directions, workouts and deliveries, for as long as they last"))
            }
            Toggle(isOn: $live.inMenuBar) {
                SettingLabel(symbol: "menubar.rectangle", title: String(localized: "Show them in the menu bar"),
                             detail: String(localized: "When off, they are only in the panel."))
            }
            .disabled(!live.enabled)
        } footer: {
            Text("Hide one from the menu bar with a right click.").formNote()
        }
        Section("Media") {
            Toggle(isOn: shared.binding(.media)) {
                SettingLabel(symbol: "music.note", title: String(localized: "Show what’s playing on the phone"))
            }
            Toggle(isOn: $live.musicOn) {
                SettingLabel(symbol: "music.note.list", title: String(localized: "Show music in the menu bar"),
                             detail: String(localized: "The cover in the menu bar; a click opens the player. The media keys control it too."))
            }
            .disabled(!live.enabled || !live.inMenuBar || !shared[.media])
        }
        Section("Apps") {
            if live.apps.isEmpty {
                Text("An app appears here once it has shown a Live Activity.").foregroundStyle(.secondary)
            }
            ForEach(live.apps.sorted { $0.value.localizedStandardCompare($1.value) == .orderedAscending }, id: \.key) { pkg, name in
                Toggle(isOn: Binding(get: { !live.off.contains(pkg) },
                                     set: { if $0 { live.off.remove(pkg) } else { live.off.insert(pkg) } })) {
                    HStack(spacing: Theme.Space.small) {
                        AppIcon(pkg: pkg, fallback: name, size: 22)
                        Text(verbatim: name)
                    }
                }
            }
            .disabled(!live.enabled)
        }
    }
}
