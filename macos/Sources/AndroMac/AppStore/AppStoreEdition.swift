// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import LocalAuthentication
import SwiftUI

// The Mac App Store edition (`ANDROMAC_APPSTORE=1`, docs/RELEASING.md). Its sandbox starts no scrcpy or
// adb, and App Review allows neither an updater nor moving the pointer and typing. Package.swift leaves
// those files out and puts this one in, which keeps the names the rest of the app uses.

/// Nothing is ever mirrored here; the buttons for it are not drawn.
@MainActor
final class ScreenMirror: ObservableObject {
    static let shared = ScreenMirror()

    /// Whoever is at the Mac: Touch ID, or its password.
    static func authenticated(_ reason: String) async -> Bool {
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }

    func reconnected(_ deviceID: String) {}
    func linkLost(_ deviceID: String) {}
    func stopAll() {}
    func stopAll(of deviceID: String) {}
    func phoneReported(deviceID: String, wirelessDebugging: Bool) {}
    func phoneProved(_ deviceID: String, proof: String, plain: Bool) {}
}

/// A call's sound comes over adb.
@MainActor
final class CallVoice: ObservableObject {
    static let shared = CallVoice()
    static let available = false
    let (busy, muted, error, warning, tried, blocked) = (false, false, String?.none, String?.none, String?.none, AppState.DeviceState?.none)

    func isOn(_ id: String?) -> Bool { false }
    func toggle(on phone: AppState.DeviceState?) {}
    func start(on phone: AppState.DeviceState?, stopsShizuku: Bool = false) {}
    func bring(from phone: AppState.DeviceState?, answering: Bool = false) {}
    func toggleMute() {}
    func devicesChanged() {}
    func wasMuted(on id: String) {}
    func wentBack(on id: String) {}
    func stop() {}
}

/// The App Store updates this edition; only which version this is stays.
@MainActor
final class UpdateCheck: ObservableObject {
    static let shared = UpdateCheck()

    nonisolated static let current = AppVersion.find(in: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") ?? AppVersion(0, 0, 0)
    nonisolated static let currentBuild = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
    nonisolated static var currentLabel: String { currentBuild > 0 ? "\(current) (\(currentBuild))" : current.description }

    nonisolated static let fromBetaCask = false

    static func openAppStore() { NSWorkspace.shared.open(URL(string: "macappstore://showUpdatesPage")!) }
}

/// The phone's list of apps is only for opening them in a window.
@MainActor
final class PhoneApps {
    static let shared = PhoneApps()

    func replace(with apps: [PhoneApp], from deviceID: String) {}
    func refreshIfUnknown(_ deviceID: String) {}
    func forget(_ deviceID: String) {}
    func clear() async {}
}

/// Read over adb, so the phone is drawn in its own colors instead.
@MainActor
final class PhoneWallpaper: ObservableObject {
    static let shared = PhoneWallpaper()

    func image(for id: String) -> NSImage? { nil }
    func refresh(_ id: String) async {}
    func forget(_ id: String) {}
}

/// Helpers that show a notification under another app's name do not run in a sandbox.
@MainActor
final class AppBanners {
    static let shared = AppBanners()

    let available = false
    func show(_ banner: AppBanner, pkg: String, label: String, otherwise: @escaping () -> Void) -> Bool { false }
    func remove(_ id: String, pkg: String?) {}
    func clear(forgotten: Bool = true) async {}
}
