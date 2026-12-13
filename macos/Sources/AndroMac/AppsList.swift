import AndroMacKit
import AppKit
import SwiftUI

// MARK: - Apps

struct AppsList: View {

    @ObservedObject private var modes = AppModes.shared
    /// Read so the list follows the phone switcher: the apps shown are the focused phone's.
    @EnvironmentObject private var state: AppState
    /// The window's search field, which belongs to the window rather than to the page.
    let query: String

    private func filtered(_ apps: [AppModes.App]) -> [AppModes.App] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return apps }
        let search = HistorySearch(q)
        return apps.filter {
            search.matches($0.label.lowercased()) || search.matches($0.pkg.lowercased())
        }
    }

    var body: some View {
        let _ = state.focusedDeviceID
        let apps = modes.apps
        let matches = filtered(apps)
        VStack(spacing: 0) {
            // A header names the three switches, so the rows under it can carry them bare.
            if !matches.isEmpty { AppColumns.header }
            List(matches) { app in
                AppColumns.row(app, modes: modes)
                    .listRowInsets(EdgeInsets(top: Theme.Space.tight, leading: Theme.Space.small,
                                              bottom: Theme.Space.tight, trailing: Theme.Space.small))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .softScrollEdges()
            .emptyState(
                matches.isEmpty,
                symbol: "square.grid.2x2",
                message: apps.isEmpty
                    ? String(localized: "Apps appear here after their first notification.")
                    : String(localized: "No apps match your search.")
            )

            if !matches.isEmpty {
                Text("Title only leaves the content on the phone; Off keeps the whole notification there. Quietly sends it to Notification Center without a banner or sound.")
                    .font(Theme.Font.label)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.Space.medium)
                    .contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
                    .padding(.horizontal, Theme.inset)
                    .padding(.vertical, Theme.Space.small)
            }
        }
        .navigationSubtitle(query.isEmpty ? Text(verbatim: "") : Text("\(matches.count) / \(apps.count)"))
    }
}

/// The page's columns: the app, what the phone sends, then this Mac's two switches.
private enum AppColumns {
    static let tier: CGFloat = 120
    static let toggle: CGFloat = 64
    static let banner: CGFloat = 104

    static var header: some View {
        HStack(spacing: Theme.Space.small) {
            Text("App").frame(maxWidth: .infinity, alignment: .leading)
            Text("Sent from phone").frame(width: tier, alignment: .leading)
            Text("On this Mac").frame(width: banner, alignment: .leading)
            Text("History").frame(width: toggle)
        }
        .font(Theme.Font.label.weight(.medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        // The list row's own insets plus its inset style's margin, so the titles sit over the cells.
        .padding(.horizontal, Theme.Space.xxlarge)
        .padding(.top, Theme.Space.small)
        .padding(.bottom, Theme.Space.tight)
    }

    @MainActor
    static func row(_ app: AppModes.App, modes: AppModes) -> some View {
        HStack(spacing: Theme.Space.small) {
            AppCell(app: app).frame(maxWidth: .infinity, alignment: .leading)
            TierPicker(app: app).frame(width: tier, alignment: .leading)
            BannerPicker(pkg: app.pkg, modes: modes).frame(width: banner, alignment: .leading)
            MacSwitch(app: app, history: true, isOn: modes.keepsHistory(app.pkg)).frame(width: toggle)
        }
    }
}

/// Notification Center's three ways to deliver: a banner with its sound, quietly into the list,
/// or not at all. A timed mute from a notification's menu shows here until it ends.
private struct BannerPicker: View {
    let pkg: String
    @ObservedObject var modes: AppModes

    private enum Style: Hashable { case banner, quiet, off }

    var body: some View {
        HStack(spacing: Theme.Space.tight) {
            Picker("On this Mac", selection: Binding<Style>(
                get: { !modes.showsBanner(pkg) ? .off : modes.quiet.contains(pkg) ? .quiet : .banner },
                set: { style in
                    modes.setBanner(style != .off, for: pkg)
                    modes.setQuiet(style == .quiet, for: pkg)
                }
            )) {
                Text("Banner").tag(Style.banner)
                Text("Quietly").tag(Style.quiet)
                Text("Off").tag(Style.off)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            if modes.isMuted(pkg) {
                Button { modes.mute(pkg, until: nil) } label: { Image(systemName: "moon.fill") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.indigo)
                    .help("Muted. Click to unmute")
            }
        }
    }
}

/// Icon, name and package; dimmed while the phone sends nothing for it.
private struct AppCell: View {
    let app: AppModes.App

    var body: some View {
        HStack(spacing: Theme.Space.small) {
            AppIcon(pkg: app.pkg, fallback: app.label, size: Theme.Size.rowIcon)
            VStack(alignment: .leading, spacing: 0) {
                Text(app.label).font(Theme.Font.heading).lineLimit(1)
                Text(app.pkg)
                    .font(Theme.Font.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.vertical, Theme.Space.hair)
        .opacity(app.mode == .off ? 0.55 : 1)
    }
}

/// What the phone sends for this app: the tier is applied on the phone (PROTOCOL §6.6).
private struct TierPicker: View {
    let app: AppModes.App

    var body: some View {
        Picker("", selection: Binding(
            get: { app.mode },
            set: { AppModes.shared.set($0, for: app.pkg) }
        )) {
            ForEach(AppModes.Mode.allCases) { mode in
                Text(mode.label).tag(mode)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .accessibilityLabel(Text("\(app.label), sent from phone"))
    }
}

/// One of the Mac's switches; off for an app the phone sends nothing for, since nothing arrives.
private struct MacSwitch: View {
    let app: AppModes.App
    /// The History switch; the Banner one otherwise.
    let history: Bool
    let isOn: Bool

    private var label: String { history ? String(localized: "History") : String(localized: "Banner") }

    var body: some View {
        Toggle(label, isOn: Binding(
            get: { isOn },
            set: { on in
                if history { AppModes.shared.setHistory(on, for: app.pkg) }
                else { AppModes.shared.setBanner(on, for: app.pkg) }
            }
        ))
            .labelsHidden()
            .toggleStyle(.checkbox)
            .disabled(app.mode == .off)
            .accessibilityLabel(Text(verbatim: "\(app.label), \(label)"))
    }
}
