// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppIntents
import CoreSpotlight
import SwiftUI

/// The apps each phone's launcher shows. Asked for when the Apps page opens, kept in memory only.
@MainActor
final class PhoneApps: ObservableObject {

    static let shared = PhoneApps()

    @Published private var byDevice: [String: [PhoneApp]] = [:]

    /// nil until the phone has answered.
    func apps(on deviceID: String) -> [PhoneApp]? { byDevice[deviceID] }

    func refresh(_ deviceID: String) {
        Task { await Server.shared.send(["t": "apps_request"], to: deviceID) }
    }

    func replace(with apps: [PhoneApp], from deviceID: String) {
        if byDevice[deviceID] != apps {
            byDevice[deviceID] = apps
            if !DemoMode.isOn { PhoneShortcuts.updateAppShortcutParameters() }     // the names Siri listens for
            updateSpotlight()
        }
        loadIcons(of: recent(on: deviceID), from: deviceID)
    }

    func forget(_ deviceID: String) {
        byDevice[deviceID] = nil
        opened[deviceID] = nil
        updateSpotlight()
    }

    /// For a reset: returns once Spotlight has let go of them.
    func clear() async {
        byDevice = [:]
        updateSpotlight()
        await spotlight?.value
    }

    private var spotlight: Task<Void, Never>?

    /// Written anew each time: an app or a phone that went while AndroMac was not running leaves nothing behind.
    private func updateSpotlight() {
        guard !DemoMode.isOn, #available(macOS 15, *) else { return }
        let apps = byDevice.values.joined().map(PhoneAppEntity.init), last = spotlight
        spotlight = Task {
            await last?.value
            do {
                try await CSSearchableIndex.default().deleteAppEntities(ofType: PhoneAppEntity.self)
                try await CSSearchableIndex.default().indexAppEntities(apps)
            } catch { NSLog("AndroMac: Spotlight: %@", error.localizedDescription) }
        }
    }

    /// Asks for the icons this Mac does not have yet, so they are there before the apps are looked at.
    func loadIcons(of apps: [PhoneApp], from deviceID: String) {
        for app in apps { _ = IconCache.shared.cachedURLOrRequest(app.pkg, from: deviceID) }
    }

    /// Asked for once when a phone connects, so the panel's row is complete the first time it opens;
    /// the Apps page asks again each time.
    func refreshIfUnknown(_ deviceID: String) { if byDevice[deviceID] == nil { refresh(deviceID) } }

    static let recentCount = 5

    /// The apps last opened from here, then the ones that last notified, as far as the phone's
    /// launcher has them.
    func recent(on deviceID: String) -> [PhoneApp] {
        let opened = (opened[deviceID] ?? []).compactMap { $0.count == 2 ? PhoneApp(pkg: $0[0], label: $0[1]) : nil }
        guard let installed = byDevice[deviceID] else { return Array(opened.prefix(Self.recentCount)) }
        let known = Dictionary(installed.map { ($0.pkg, $0) }, uniquingKeysWith: { first, _ in first })
        var found: [PhoneApp] = []
        let notified = NotificationHistory.shared.entries.lazy.filter { $0.peer == deviceID }.map(\.pkg)
        for pkg in Array(opened.map(\.pkg)) + Array(notified) {
            guard found.count < Self.recentCount else { break }
            if let app = known[pkg], !found.contains(app) { found.append(app) }
        }
        return found
    }

    @Published private var opened = Store.shared.recentApps { didSet { Store.shared.recentApps = opened } }

    private func note(_ app: PhoneApp, on deviceID: String) {
        opened[deviceID] = Array(([[app.pkg, app.label]] + (opened[deviceID] ?? []).filter { $0.first != app.pkg }).prefix(Self.recentCount))
    }

    /// [fromMenu]: from where nothing would say why it did not open, so the phone's page does.
    static func open(_ app: PhoneApp, on phone: AppState.DeviceState, fromMenu: Bool = false) {
        shared.note(app, on: phone.id)
        ScreenMirror.shared.start(deviceID: phone.id, host: phone.host, title: phone.name, app: app, fromMenu: fromMenu)
    }
}

/// The panel's row of apps used last; a click opens one in a window of its own.
struct RecentApps: View {
    let phone: AppState.DeviceState
    @EnvironmentObject private var state: AppState
    @ObservedObject private var phoneApps = PhoneApps.shared
    @ObservedObject private var history = NotificationHistory.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if phone.caps.contains("apps") {
            let apps = phoneApps.recent(on: phone.id)
            Group {
                if !apps.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: Theme.Space.tight) {
                        HoverReveal { hovered in
                            Button { state.showMainWindow(.apps) } label: {
                                HStack(spacing: Theme.Space.small) {
                                    SectionTitle("Apps")
                                    SectionChevron(lit: hovered)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .help("All the phone’s apps")
                        HStack(spacing: 0) {
                            // On its way to the front it passes over the others.
                            ForEach(apps) { AppTile(app: $0, phone: phone, small: true).zIndex($0 == apps.first ? 1 : 0) }
                            // A short row keeps the full one's columns.
                            ForEach(apps.count..<PhoneApps.recentCount, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                        }
                        // The app just opened glides to the front; another phone's row is simply another row.
                        .animation(reduceMotion ? nil : Theme.Motion.unfold, value: apps.map(\.pkg))
                        .id(phone.id)
                        // The room for the dot of an open app belongs to the gap under the row.
                        .padding(.bottom, -Theme.Space.tight)
                    }
                    .padding(.top, Theme.titleLift)
                } else {
                    Color.clear.frame(height: 0)
                }
            }
        }
    }
}

/// The phone's apps as Launchpad lays them out; a click opens one in a window of its own.
struct AppLauncher: View {

    @EnvironmentObject private var state: AppState
    @ObservedObject private var phoneApps = PhoneApps.shared
    /// The phone has not answered: it gives the list only once it has notification access.
    @State private var unanswered = false
    fileprivate static let columns = [GridItem(.adaptive(minimum: 88), spacing: Theme.Space.small)]
    /// The window's search field, which belongs to the window rather than to the page.
    let query: String

    private var phone: AppState.DeviceState? {
        state.focusedDevice.flatMap { $0.caps.contains("apps") ? $0 : nil }
    }

    var body: some View {
        let apps = phone.flatMap { phoneApps.apps(on: $0.id) }
        let matches = matching(apps ?? [])
        ScrollView {
            if let phone {
                VStack(spacing: Theme.Space.large) {
                    MirrorStatus(deviceID: phone.id, name: AppState.displayName(phone.name) ?? phone.name,
                                 canOpenOnPhone: phone.caps.contains("debugging"))
                    // A search looks through everything, so it is one list then.
                    if apps != nil, matches.count == apps?.count { RecentGrid(phone: phone) }
                    LazyVGrid(columns: Self.columns, spacing: Theme.Space.tight) {
                        ForEach(matches) { AppTile(app: $0, phone: phone) }
                    }
                }
                .padding(Theme.inset)
            }
        }
        .softScrollEdges()
        .overlay {
            if let phone, apps == nil, !unanswered, state.devices.contains(where: { $0.id == phone.id }) { ProgressView() }
        }
        .emptyState(phone == nil || (apps == nil ? unanswered : matches.isEmpty), symbol: "square.grid.2x2",
                    message: state.focusedDevice == nil ? String(localized: "Phone not connected")
                        : phone == nil ? String(localized: "Update AndroMac on the phone to open its apps here.")
                        : apps == nil ? String(localized: "On your phone, open AndroMac → Settings → Permissions and allow notification access")
                        : String(localized: "No apps match your search."))
        .onChange(of: phone?.id, initial: true) { _, id in if let id { phoneApps.refresh(id) } }
        .task(id: phone?.id) {
            unanswered = false
            unanswered = (try? await Task.sleep(for: .seconds(5))) != nil
        }
        // The tiles in view ask for theirs first; then the rest, a few at a time, before they are scrolled to.
        .task(id: apps?.count) {
            guard let id = phone?.id, let apps else { return }
            for start in stride(from: 0, to: apps.count, by: 8) {
                guard (try? await Task.sleep(for: .milliseconds(200))) != nil else { return }
                phoneApps.loadIcons(of: Array(apps[start..<min(start + 8, apps.count)]), from: id)
            }
        }
    }

    private func matching(_ apps: [PhoneApp]) -> [PhoneApp] {
        let q = HistorySearch.key(query.trimmingCharacters(in: .whitespaces))
        guard !q.isEmpty else { return apps }
        let search = HistorySearch(q)
        // By name; a package name only when no app is called that.
        let named = apps.filter { search.matches(HistorySearch.key($0.label)) }
        return named.isEmpty ? apps.filter { search.matches(HistorySearch.key($0.pkg)) } : named
    }
}

/// Above all the apps: the panel's recent ones, in the same columns. A view of its own, so that a
/// notification redraws these few and not the whole page.
private struct RecentGrid: View {
    let phone: AppState.DeviceState
    @ObservedObject private var phoneApps = PhoneApps.shared
    @ObservedObject private var history = NotificationHistory.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let recent = phoneApps.recent(on: phone.id)
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.small) {
                SectionTitle("Recent")
                LazyVGrid(columns: AppLauncher.columns, spacing: Theme.Space.tight) {
                    ForEach(recent) { AppTile(app: $0, phone: phone).zIndex($0 == recent.first ? 1 : 0) }
                }
                .animation(reduceMotion ? nil : Theme.Motion.unfold, value: recent.map(\.pkg))
                .id(phone.id)
                Divider().padding(.bottom, Theme.Space.small)
                SectionTitle("All apps")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct AppTile: View {
    let app: PhoneApp
    let phone: AppState.DeviceState
    /// In the panel: a smaller icon and a quieter name.
    var small = false
    @ObservedObject private var mirror = ScreenMirror.shared

    var body: some View {
        let open = mirror.isOpen(app, on: phone.id)
        let starting = mirror.starting(on: phone.id) == app
        Button { PhoneApps.open(app, on: phone) } label: {
            VStack(spacing: small ? Theme.Space.hair : Theme.Space.tight) {
                AppIcon(pkg: app.pkg, fallback: app.label, size: small ? Theme.Module.circle - 4 : Theme.Size.launcherIcon)
                    .opacity(starting ? 0.4 : 1)
                    .overlay { if starting { ProgressView().controlSize(.small) } }
                Text(app.label)
                    .font(Theme.Font.label)
                    // On the panel as the names of the round buttons above.
                    .foregroundStyle(small ? AnyShapeStyle(Theme.detail) : AnyShapeStyle(.primary))
                    .lineLimit(1)
                    .padding(.horizontal, small ? 1 : Theme.Space.tight)
                // As in the Dock: a dot under an app that has a window open.
                Circle().fill(open ? AnyShapeStyle(.secondary) : AnyShapeStyle(.clear)).frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, small ? Theme.Space.tight : Theme.Space.small)
            .padding(.bottom, small ? 0 : Theme.Space.small)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
            .hoverHighlight(bleed: 0)
        }
        .buttonStyle(.plain)
        .disabled(mirror.phase(phone.id).busy)
        .help("Open \(app.label) in a window")
        .accessibilityLabel(Text(verbatim: app.label))
        .accessibilityValue(open ? Text("Open") : Text(verbatim: ""))
        .contextMenu {
            Button("Open in a Window", systemImage: "macwindow") { PhoneApps.open(app, on: phone) }
            if open {
                Button("Close Window", systemImage: "xmark") { mirror.stop(phone.id, app: app) }
            }
        }
        .onAppear { _ = IconCache.shared.cachedURLOrRequest(app.pkg, from: phone.id) }
    }
}
