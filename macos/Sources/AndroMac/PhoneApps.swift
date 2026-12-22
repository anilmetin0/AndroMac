// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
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
        if byDevice[deviceID] != apps { byDevice[deviceID] = apps }
    }

    func forget(_ deviceID: String) { byDevice[deviceID] = nil }

    static func open(_ app: PhoneApp, on phone: AppState.DeviceState) {
        ScreenMirror.shared.start(deviceID: phone.id, host: phone.host, title: phone.name, app: app)
    }
}

/// The phone's apps as Launchpad lays them out; a click opens one in a window of its own.
struct AppLauncher: View {

    @EnvironmentObject private var state: AppState
    @ObservedObject private var phoneApps = PhoneApps.shared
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
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: Theme.Space.small)],
                              spacing: Theme.Space.tight) {
                        ForEach(matches) { AppTile(app: $0, phone: phone) }
                    }
                }
                .padding(Theme.inset)
            }
        }
        .softScrollEdges()
        .overlay {
            if let phone, apps == nil, state.devices.contains(where: { $0.id == phone.id }) { ProgressView() }
        }
        .emptyState(phone == nil || (apps != nil && matches.isEmpty), symbol: "square.grid.2x2",
                    message: state.focusedDevice == nil ? String(localized: "Phone not connected")
                        : phone == nil ? String(localized: "Update AndroMac on the phone to open its apps here.")
                        : String(localized: "No apps match your search."))
        .onChange(of: phone?.id, initial: true) { _, id in if let id { phoneApps.refresh(id) } }
    }

    private func matching(_ apps: [PhoneApp]) -> [PhoneApp] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return apps }
        let search = HistorySearch(q)
        return apps.filter { search.matches($0.label.lowercased()) || search.matches($0.pkg.lowercased()) }
    }
}

private struct AppTile: View {
    let app: PhoneApp
    let phone: AppState.DeviceState
    @ObservedObject private var mirror = ScreenMirror.shared

    var body: some View {
        let open = mirror.isOpen(app, on: phone.id)
        let starting = mirror.starting(on: phone.id) == app
        Button { PhoneApps.open(app, on: phone) } label: {
            VStack(spacing: Theme.Space.tight) {
                AppIcon(pkg: app.pkg, fallback: app.label, size: Theme.Size.launcherIcon)
                    .opacity(starting ? 0.4 : 1)
                    .overlay { if starting { ProgressView().controlSize(.small) } }
                Text(app.label)
                    .font(Theme.Font.label)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.center)
                // As in the Dock: a dot under an app that has a window open.
                Circle().fill(open ? AnyShapeStyle(.secondary) : AnyShapeStyle(.clear)).frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Theme.Space.small)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.tile, style: .continuous))
            .hoverHighlight()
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
        // The icon is asked for once its tile comes into view, not for every app at once.
        .onAppear { _ = IconCache.shared.cachedURLOrRequest(app.pkg, from: phone.id) }
    }
}
