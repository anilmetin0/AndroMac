// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AppKit
import AVFoundation
import CoreBluetooth
import SwiftUI

/// The macOS grants AndroMac uses, read live. One list for the welcome window and Settings.
///
/// Read when the app becomes active again, which is when a change made in System Settings shows up,
/// and right after an Allow click. Nothing polls (docs/ENERGY.md).
@MainActor
final class SystemPermissions: NSObject, ObservableObject, CBCentralManagerDelegate {

    static let shared = SystemPermissions()

    enum Grant: Equatable {
        case allowed
        /// macOS has not asked yet; Allow raises the system prompt.
        case notAsked
        /// Refused or turned off; only System Settings can change it.
        case denied
        case checking
    }

    enum Kind: String, CaseIterable, Identifiable {
        case notifications, localNetwork, bluetooth, microphone
        var id: String { rawValue }
    }

    @Published private(set) var microphone = Grant.checking
    @Published private(set) var bluetooth = Grant.checking

    /// Created only by an Allow click: a central manager is what makes macOS ask for Bluetooth.
    /// It never scans.
    private var central: CBCentralManager?

    /// True on the very first launch until the welcome window's page asks, or is passed over.
    @Published private(set) var held = false
    @Published private(set) var asking = false

    /// Something macOS has not asked about yet.
    var canAsk: Bool { !asking && (Kind.allCases.contains { grant($0) == .notAsked } || MacControl.shared.lockedPlayer?.grant == .notAsked) }

    func hold() { held = true }

    /// Shows notifications and looks for the phone, which is when macOS asks about both.
    func goOnAir() {
        held = false
        Task { await NotificationMirror.shared.askToNotify() }
        Task { await Server.shared.start() }
    }

    /// Every question macOS still has, each after the last was answered. The local network comes
    /// last: macOS tells no app what was answered there.
    func askAll() {
        guard canAsk, !DemoMode.isOn else { return }
        asking = true
        Task {
            await NotificationMirror.shared.askToNotify()
            if bluetooth == .notAsked {
                request(.bluetooth)
                for await grant in $bluetooth.values where grant != .notAsked { break }
            }
            if microphone == .notAsked {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
                refresh()
            }
            await MacControl.shared.askPlayer()
            asking = false
            goOnAir()
        }
    }

    override private init() {
        super.init()
        _ = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { SystemPermissions.shared.refresh() } }
        refresh()
    }

    func refresh() {
        // A demo shows one fixed mix, so a screenshot does not depend on the machine it ran on.
        if DemoMode.isOn {
            microphone = .notAsked; bluetooth = .allowed
            return
        }
        NotificationMirror.shared.refreshAuthorization()
        let microphone: Grant = switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized: .allowed
            case .notDetermined: .notAsked
            default: .denied
        }
        let bluetooth: Grant = switch CBManager.authorization {
            case .allowedAlways: .allowed
            case .notDetermined: .notAsked
            default: .denied
        }
        set(\.microphone, microphone)
        set(\.bluetooth, bluetooth)
        MacControl.shared.refresh()
        MacControl.shared.lookAtPlayers()
    }

    /// Published fields notify even when the value is equal; every activation would redraw both lists.
    private func set(_ field: ReferenceWritableKeyPath<SystemPermissions, Grant>, _ value: Grant) {
        if self[keyPath: field] != value { self[keyPath: field] = value }
    }

    func grant(_ kind: Kind) -> Grant {
        switch kind {
        case .notifications where held: return .notAsked
        case .localNetwork where held: return .notAsked
        case .notifications:
            switch AppState.shared.notificationsAuthorized {
            case true?: return .allowed
            case false?: return .denied
            case nil: return .checking
            }
        case .localNetwork:
            // macOS offers no way to read this grant; a Mac that could be announced is the evidence.
            if AppState.shared.unseen { return .denied }
            switch AppState.shared.status {
            case .listening, .connected: return .allowed
            // No network, or no key to go on the air with, says nothing about this grant.
            case .failed: return Store.shared.keychainDenied || Store.shared.keychainLocked || NetworkInfo.localIPv4() == nil ? .checking : .denied
            case .stopped: return DemoMode.isOn ? .allowed : .checking
            }
        case .bluetooth: return bluetooth
        case .microphone: return microphone
        }
    }

    /// Raise the system prompt when macOS still can, otherwise open the exact pane.
    func request(_ kind: Kind) {
        guard !DemoMode.isOn else { return }
        switch (kind, grant(kind)) {
        case (.notifications, .notAsked), (.localNetwork, .notAsked): goOnAir()
        case (.microphone, .notAsked):
            Task {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
                refresh()
            }
        case (.bluetooth, .notAsked):
            central = CBCentralManager(delegate: self, queue: nil)
        default:
            Self.openSettings(kind)
        }
    }

    static func openSettings(_ kind: Kind) {
        let privacy = "com.apple.preference.security?Privacy_"
        let url: String
        switch kind {
        case .notifications:
            url = "com.apple.Notifications-Settings.extension?id="
                + (Bundle.main.bundleIdentifier ?? "")
        case .localNetwork: url = privacy + "LocalNetwork"
        case .bluetooth: url = privacy + "Bluetooth"
        case .microphone: url = privacy + "Microphone"
        }
        openPane(url)
    }

    static func openPane(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:" + pane) { NSWorkspace.shared.open(url) }
    }

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in
            self.refresh()
            BluetoothCalls.shared.setUp()
        }
    }
}

/// The permission rows, for a grouped `Form`: what each grant is for, its state, and Allow.
struct PermissionList: View {

    @ObservedObject private var permissions = SystemPermissions.shared
    @ObservedObject private var state = AppState.shared
    /// Settings lists the Keychain as well; the welcome window only when it was refused.
    var showsKeychain = true

    var body: some View {
        ForEach(SystemPermissions.Kind.allCases) { kind in
            PermissionRow(kind: kind, grant: permissions.grant(kind))
        }
        PlayerAccess()
#if !APPSTORE
        ControlAccess()
#endif
        if showsKeychain || Store.shared.keychainDenied {
            LabeledContent {
                if Store.shared.keychainDenied {
                    Button("Retry") {
                        Store.shared.retryKeychain()
                        Task { await Server.shared.stop(); await Server.shared.start() }
                    }
                } else {
                    PermissionStatus(text: String(localized: "Allowed"), tone: .green)
                }
            } label: {
                SettingLabel(symbol: "key", title: String(localized: "Keychain"),
                             detail: String(localized: "Stores the key used to recognize this Mac"))
            }
        }
    }
}

#if !APPSTORE
/// The access behind the trackpad, the keyboard and Fill code. macOS keeps it apart from the others:
/// it has no prompt, so Allow opens System Settings with a guide beside it.
struct ControlAccess: View {
    /// The trackpad is on and does nothing without this.
    var isMissed = false
    @ObservedObject private var control = MacControl.shared

    var body: some View {
        LabeledContent {
            if control.trusted { PermissionStatus(text: String(localized: "Allowed"), tone: .green) }
            else { Button("Allow…") { control.allow() } }
        } label: {
            SettingLabel(symbol: "cursorarrow.rays", title: String(localized: "Control this Mac"),
                         detail: isMissed ? String(localized: "The trackpad and keyboard do not work until macOS allows this")
                             : String(localized: "For the phone’s trackpad and keyboard, and for Fill code"),
                         tone: isMissed ? .orange : .secondary)
        }
    }
}
#endif

/// Music's or Spotify's buttons on the phone. Shown only until macOS allows it, and while the player runs:
/// macOS answers for no other.
struct PlayerAccess: View {
    @ObservedObject private var control = MacControl.shared

    var body: some View {
        if let (player, grant) = control.lockedPlayer {
            LabeledContent {
                Button(grant == .denied ? "Open Settings" : "Allow") { control.allowPlayer() }
            } label: {
                SettingLabel(symbol: "playpause", title: String(localized: "Control \(player.name)"),
                             detail: String(localized: "Paired phones can play, pause, skip and seek."))
            }
        }
    }
}

private struct PermissionRow: View {
    let kind: SystemPermissions.Kind
    let grant: SystemPermissions.Grant

    var body: some View {
        LabeledContent {
            switch grant {
            case .allowed:
                PermissionStatus(text: String(localized: "Allowed"), tone: .green)
            case .checking:
                PermissionStatus(text: String(localized: "Checking…"), tone: .secondary)
            case .notAsked:
                Button("Allow") { SystemPermissions.shared.request(kind) }
            case .denied:
                Button("Open Settings") { SystemPermissions.openSettings(kind) }
            }
        } label: {
            SettingLabel(symbol: symbol, title: title, detail: detail)
        }
    }

    private var symbol: String {
        switch kind {
        case .notifications: return "bell.badge"
        case .localNetwork: return "network"
        case .bluetooth: return "dot.radiowaves.left.and.right"
        case .microphone: return "mic"
        }
    }

    private var title: String {
        switch kind {
        case .notifications: return String(localized: "Notifications")
        case .localNetwork: return String(localized: "Local Network")
        case .bluetooth: return String(localized: "Bluetooth")
        case .microphone: return String(localized: "Microphone")
        }
    }

    private var detail: String {
        switch kind {
        case .notifications: return String(localized: "Shows your phone’s notifications")
        case .localNetwork: return String(localized: "Finds your phone on Wi-Fi")
        case .bluetooth: return String(localized: "Connects your phone for calls")
        case .microphone: return String(localized: "Uses the Mac’s microphone for calls")
        }
    }
}

/// A settings row's title: a quiet symbol in its own column, the title, and a line under it.
/// Shared by every settings page, so the icons line up in one column everywhere.
struct SettingLabel: View {
    let symbol: String
    let title: String
    var detail: String? = nil
    var tone: Color = .secondary

    var body: some View {
        HStack(spacing: Theme.Space.small) {
            Image(systemName: symbol)
                .font(Theme.Font.heading)
                .foregroundStyle(tone)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail)
                        .font(Theme.Font.label)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct PermissionStatus: View {
    let text: String
    let tone: Color

    var body: some View {
        HStack(spacing: Theme.Space.tight) {
            Circle().fill(tone).frame(width: 7, height: 7)
            Text(text).font(Theme.Font.label).foregroundStyle(.secondary)
        }
    }
}
