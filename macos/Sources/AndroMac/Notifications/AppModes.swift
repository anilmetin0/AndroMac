// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import Foundation
import SwiftUI

/// The Mac's mirror of the per-app tiers on the phone, and the Mac's own per-app banner and
/// history switches.
///
/// The filter is applied ON THE PHONE (PROTOCOL §6.6); this list exists only to display them and
/// to change them remotely. A change goes to the phone as `app_mode`, the phone applies it and
/// sends the current list back as `app_modes` — the phone is the single source of truth.
@MainActor
final class AppModes: ObservableObject {

    static let shared = AppModes()

    enum Mode: Int, CaseIterable, Identifiable, Sendable {
        // In the order they are offered, the most first.
        case full = 2
        case titleOnly = 1
        case off = 0

        var id: Int { rawValue }

        var label: String {
            switch self {
            case .off: return String(localized: "Nothing")
            case .titleOnly: return String(localized: "App name only")
            case .full: return String(localized: "Everything")
            }
        }

        var meaning: String {
            switch self {
            case .off: return String(localized: "This app’s notifications stay on the phone")
            case .titleOnly: return String(localized: "You see that something came. What it says stays on the phone")
            case .full: return String(localized: "Title, text, picture and buttons")
            }
        }
    }

    /// How a notification shows up on this Mac, Notification Center's three ways.
    enum Alert: CaseIterable, Identifiable {
        case banner, quiet, none

        var id: Self { self }

        var label: String {
            switch self {
            case .banner: return String(localized: "Banner")
            case .quiet: return String(localized: "Quietly")
            case .none: return String(localized: "No alert")
            }
        }

        var meaning: String {
            switch self {
            case .banner: return String(localized: "Appears in the corner of the screen, with a sound")
            case .quiet: return String(localized: "Goes to Notification Center without a banner or a sound")
            case .none: return String(localized: "Only in AndroMac, if it is kept in the history")
            }
        }
    }

    struct App: Identifiable, Equatable, Sendable {
        let pkg: String
        let label: String
        var mode: Mode
        var id: String { pkg }
    }

    /// Per phone: each one has its own apps and its own tiers, and its `app_modes` must not
    /// overwrite another phone's list. Keyed by `PairedDevice.id`.
    @Published private var byDevice: [String: [App]] = [:]

    /// The phone the Apps tab and the panel are showing.
    private var focused: String? { AppState.shared.focusedDevice?.id }

    /// The focused phone's apps, which is what the Apps tab lists.
    var apps: [App] { focused.flatMap { byDevice[$0] } ?? [] }

    nonisolated static func parse(_ raw: [[String: Any]]) -> [App] {
        raw.prefix(2000).compactMap { item -> App? in
            guard let pkg = item["pkg"] as? String, !pkg.isEmpty else { return nil }
            return App(
                pkg: pkg.limited(to: 256),
                label: (item["label"] as? String ?? pkg).limited(to: 200),
                mode: Mode(rawValue: item["mode"] as? Int ?? 2) ?? .full
            )
        }
        .sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }

    func replace(with apps: [App], from peer: String) {
        if byDevice[peer] != apps { byDevice[peer] = apps }
    }

    /// An optimistic update on one phone; replaced once it confirms with `app_modes`. `peer` nil
    /// means the focused phone (the Apps tab). Rolled back if the send fails: with no connection
    /// (the "Mute" action on a notification also lands here) the UI used to show "applied" while
    /// nothing changed on the phone.
    func set(_ mode: Mode, for pkg: String, on peer: String? = nil) {
        guard let peer = peer ?? focused else { return }
        let previous = byDevice[peer]?.first { $0.pkg == pkg }?.mode
        if let index = byDevice[peer]?.firstIndex(where: { $0.pkg == pkg }) {
            byDevice[peer]?[index].mode = mode
        }
        Task {
            let sent = await Server.shared.send(["t": "app_mode", "pkg": pkg, "mode": mode.rawValue], to: peer)
            if !sent, let previous, let index = self.byDevice[peer]?.firstIndex(where: { $0.pkg == pkg }) {
                self.byDevice[peer]?[index].mode = previous
            }
        }
    }

    // MARK: on this Mac

    /// What the Mac does with an app's notifications once they arrive. Kept on the Mac, by
    /// package, for every phone: a banner and a history entry are this Mac's business, while the
    /// tier above decides what leaves the phone at all.
    @Published private(set) var bannerOff = Store.shared.bannerOffApps
    @Published private(set) var historyOff = Store.shared.historyOffApps

    @Published private(set) var mutedUntil = Store.shared.mutedApps.mapValues { Date(timeIntervalSince1970: $0) }
    @Published private(set) var quiet = Store.shared.quietApps

    func showsBanner(_ pkg: String) -> Bool { !bannerOff.contains(pkg) }

    /// Muted or quiet: Notification Center's "deliver quietly", no banner and no sound, the
    /// notification still goes to the list and the history.
    func isQuiet(_ pkg: String) -> Bool {
        quiet.contains(pkg) || (mutedUntil[pkg].map { $0 > Date() } ?? false)
    }

    /// Each app's own sound; an app without one has the sound of all notifications.
    @Published private(set) var sounds = Store.shared.appSounds

    func setSound(_ name: String, for pkg: String) {
        sounds[pkg] = name.isEmpty ? nil : name
        Store.shared.appSounds = sounds
    }

    func mode(of app: App) -> Binding<Mode> {
        Binding(get: { app.mode }, set: { self.set($0, for: app.pkg) })
    }

    func alert(of pkg: String) -> Alert { !showsBanner(pkg) ? .none : quiet.contains(pkg) ? .quiet : .banner }

    func setAlert(_ alert: Alert, for pkg: String) {
        setBanner(alert != .none, for: pkg)
        setQuiet(alert == .quiet, for: pkg)
    }

    func history(of pkg: String) -> Binding<Bool> {
        Binding(get: { self.keepsHistory(pkg) }, set: { self.setHistory($0, for: pkg) })
    }

    /// What is set for an app, in one line.
    func summary(_ app: App) -> String {
        guard app.mode != .off else { return String(localized: "Nothing is sent") }
        var parts = [app.mode.label, alert(of: app.pkg).label]
        if !keepsHistory(app.pkg) { parts.append(String(localized: "No history")) }
        return parts.joined(separator: " · ")
    }

    /// Where "Mute for Today" ends.
    static var endOfToday: Date {
        let calendar = Calendar.current
        return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date()
    }

    func isMuted(_ pkg: String) -> Bool { mutedUntil[pkg].map { $0 > Date() } ?? false }

    /// `nil` unmutes.
    func mute(_ pkg: String, until end: Date?) {
        guard !pkg.isEmpty else { return }
        mutedUntil = mutedUntil.filter { $0.value > Date() }
        mutedUntil[pkg] = end
        Store.shared.mutedApps = mutedUntil.mapValues(\.timeIntervalSince1970)
    }

    func setQuiet(_ on: Bool, for pkg: String) {
        guard !pkg.isEmpty else { return }
        if on { quiet.insert(pkg) } else { quiet.remove(pkg) }
        Store.shared.quietApps = quiet
    }
    func keepsHistory(_ pkg: String) -> Bool { !historyOff.contains(pkg) }

    func setBanner(_ on: Bool, for pkg: String) {
        guard !pkg.isEmpty else { return }
        if on { bannerOff.remove(pkg) } else { bannerOff.insert(pkg) }
        Store.shared.bannerOffApps = bannerOff
    }

    func setHistory(_ on: Bool, for pkg: String) {
        guard !pkg.isEmpty else { return }
        if on { historyOff.remove(pkg) } else { historyOff.insert(pkg) }
        Store.shared.historyOffApps = historyOff
    }

    func clear() { byDevice = [:] }
}
