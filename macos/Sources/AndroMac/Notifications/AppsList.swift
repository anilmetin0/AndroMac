// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

/// Every app that has sent a notification, as System Settings lists them: the ones heard from last
/// on top, what is set for each under its name, and a page of its own behind it.
struct AppsList: View {

    @ObservedObject private var modes = AppModes.shared
    /// Read so the list follows the phone switcher: the apps shown are the focused phone's.
    @EnvironmentObject private var state: AppState
    /// The window's search field, which belongs to the window rather than to the page.
    let query: String
    /// The app whose page was opened last: Back returns to its row.
    @MainActor private static var opened: String?

    private func filtered(_ apps: [AppModes.App]) -> [AppModes.App] {
        let q = HistorySearch.key(query.trimmingCharacters(in: .whitespaces))
        guard !q.isEmpty else { return apps }
        let search = HistorySearch(q)
        // By name; a package name only when no app is called that.
        let named = apps.filter { search.matches(HistorySearch.key($0.label)) }
        return named.isEmpty ? apps.filter { search.matches(HistorySearch.key($0.pkg)) } : named
    }

    /// `row`: an identity apart from the app's own row further down.
    fileprivate static func latest(_ apps: [AppModes.App], phone: String?) -> [(row: String, app: AppModes.App, date: Date)] {
        let known = Dictionary(apps.map { ($0.pkg, $0) }, uniquingKeysWith: { first, _ in first })
        var out: [(row: String, app: AppModes.App, date: Date)] = []
        for entry in NotificationHistory.shared.entries where entry.peer == phone && !out.contains(where: { $0.app.pkg == entry.pkg }) {
            guard let app = known[entry.pkg] else { continue }
            out.append(("latest " + entry.pkg, app, entry.date))
            if out.count == 4 { break }
        }
        return out
    }

    var body: some View {
        let _ = state.focusedDeviceID
        let apps = modes.apps
        let matches = filtered(apps)
        ScrollViewReader { scroll in
            List {
                if query.isEmpty { LatestApps(apps: apps, phone: state.focusedDevice?.id, title: title, row: row) }
                ForEach(matches) { row($0) }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .softScrollEdges()
            .onAppear {
                if let last = Self.opened,
                   !Self.latest(apps, phone: state.focusedDevice?.id).contains(where: { $0.app.pkg == last }) {
                    scroll.scrollTo(last, anchor: .center)
                }
                Self.opened = nil
            }
        }
        .emptyState(
            matches.isEmpty,
            symbol: "square.grid.2x2",
            message: state.focusedDevice == nil ? String(localized: "Phone not connected") : apps.isEmpty
                ? String(localized: "Apps appear here after their first notification.")
                : String(localized: "No apps match your search.")
        )
        .navigationSubtitle(query.isEmpty ? Text(verbatim: "") : Text("\(matches.count) / \(apps.count)"))
    }

    /// A row, not a section's header: the system pins that one to the top on a dark band.
    private func title(_ text: LocalizedStringKey) -> some View {
        Text(text).font(Theme.Font.label.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, Theme.Space.medium).padding(.bottom, Theme.Space.tight)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ app: AppModes.App, date: Date? = nil) -> some View {
        AppRow(app: app, date: date, modes: modes) {
            Self.opened = app.pkg
            state.follow(.appNotification(app.pkg))
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

/// The apps heard from last. On its own, so a notification that arrives redraws these rows and not the whole list.
private struct LatestApps<Title: View, Row: View>: View {
    let apps: [AppModes.App]
    let phone: String?
    let title: (LocalizedStringKey) -> Title
    let row: (AppModes.App, Date?) -> Row
    @ObservedObject private var history = NotificationHistory.shared

    var body: some View {
        let latest = AppsList.latest(apps, phone: phone)
        if !latest.isEmpty {
            title("Latest notifications")
            ForEach(latest, id: \.row) { row($0.app, $0.date) }
            title("All apps").padding(.top, Theme.Space.medium)
        }
    }
}

private struct AppRow: View {
    let app: AppModes.App
    let date: Date?
    @ObservedObject var modes: AppModes
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: Theme.Space.medium) {
                AppIcon(pkg: app.pkg, fallback: app.label, size: 32)
                VStack(alignment: .leading, spacing: Theme.Space.hair) {
                    Text(app.label).font(Theme.Font.heading).lineLimit(1)
                    Text(modes.summary(app)).font(Theme.Font.label).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: Theme.Space.tight)
                if modes.isMuted(app.pkg) {
                    Image(systemName: "moon.fill").foregroundStyle(.indigo).accessibilityLabel("Muted")
                }
                if let date { RelativeTime(date: date).font(Theme.Font.label).foregroundStyle(.secondary).fixedSize() }
                Image(systemName: "chevron.right").font(Theme.Font.label.weight(.semibold)).foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Theme.Space.small)
            .padding(.horizontal, Theme.Space.medium)
            .hoverHighlight(bleed: 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The same choices without leaving the list.
        .contextMenu {
            Picker("Sent from phone", selection: modes.mode(of: app)) {
                ForEach(AppModes.Mode.allCases) { Text($0.label).tag($0) }
            }
            Picker("On this Mac", selection: Binding(get: { modes.alert(of: app.pkg) }, set: { modes.setAlert($0, for: app.pkg) })) {
                ForEach(AppModes.Alert.allCases) { Text($0.label).tag($0) }
            }
            .disabled(app.mode == .off)
            Divider()
            Toggle("Keep in history", isOn: modes.history(of: app.pkg)).disabled(app.mode == .off)
        }
    }
}

/// One app's page: a picture of what its next notification will do, and the choices that decide it,
/// each saying what it means.
struct AppNotificationPage: View {
    let pkg: String
    @ObservedObject private var modes = AppModes.shared
    @EnvironmentObject private var state: AppState
    @State private var sounds: [URL] = []

    var body: some View {
        let _ = state.focusedDeviceID
        let app = modes.apps.first { $0.pkg == pkg }
        Form {
            if let app {
                Section {
                    AlertPreview(app: app, modes: modes)
                }
                Section("Sent from phone") {
                    ForEach(AppModes.Mode.allCases) { mode in
                        ChoiceRow(title: mode.label, meaning: mode.meaning, on: app.mode == mode) { modes.set(mode, for: pkg) }
                    }
                }
                Section("On this Mac") {
                    ForEach(AppModes.Alert.allCases) { alert in
                        ChoiceRow(title: alert.label, meaning: alert.meaning, on: modes.alert(of: pkg) == alert) {
                            modes.setAlert(alert, for: pkg)
                        }
                    }
                }
                .disabled(app.mode == .off)
                Section {
                    sound
                    mute
                    Toggle(isOn: modes.history(of: pkg)) {
                        SettingLabel(symbol: "clock.arrow.circlepath", title: String(localized: "Keep in history"),
                                     detail: String(localized: "Listed in the panel and on the Notifications page"))
                    }
                }
                .disabled(app.mode == .off)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .softScrollEdges()
        .emptyState(app == nil, symbol: "app.badge", message: String(localized: "Phone not connected"))
        .onAppear { sounds = AlertSound.files }
    }

    private var sound: some View {
        Picker(selection: Binding(get: { modes.sounds[pkg] ?? "" }, set: { name in
            modes.setSound(name, for: pkg)
            if let heard = AlertSound.name(for: pkg) { AlertSound.preview(heard) }
        })) {
            Text("Same as other apps").tag("")
            Text("No sound").tag(AlertSound.none)
            Divider()
            ForEach(sounds, id: \.self) { Text($0.deletingPathExtension().lastPathComponent).tag($0.lastPathComponent) }
        } label: {
            SettingLabel(symbol: "music.note", title: String(localized: "Notification sound"))
        }
        .disabled(modes.alert(of: pkg) != .banner || !Store.shared.notificationSound)
    }

    private var mute: some View {
        LabeledContent {
            Menu {
                if modes.isMuted(pkg) { Button("Unmute") { modes.mute(pkg, until: nil) } }
                Button("Mute for 1 Hour") { modes.mute(pkg, until: Date().addingTimeInterval(3600)) }
                Button("Mute for Today") { modes.mute(pkg, until: AppModes.endOfToday) }
            } label: {
                if modes.isMuted(pkg), let end = modes.mutedUntil[pkg] { Text(end, style: .time) } else { Text("Off") }
            }
            .fixedSize()
        } label: {
            SettingLabel(symbol: "moon", title: String(localized: "Mute for a while"))
        }
        .disabled(modes.alert(of: pkg) != .banner)
    }
}

/// One of a few, with a line under it that says what it does.
private struct ChoiceRow: View {
    let title: String
    let meaning: String
    let on: Bool
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            HStack(spacing: Theme.Space.small) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(meaning).font(Theme.Font.label).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// The app's next notification where it will land: in the corner of the screen, in Notification
/// Center, in AndroMac's own list, or nowhere. The words are its last notification's.
private struct AlertPreview: View {
    let app: AppModes.App
    @ObservedObject var modes: AppModes
    @ObservedObject private var history = NotificationHistory.shared
    @EnvironmentObject private var state: AppState
    @AppStorage("appNameOnly") private var appNameOnly = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Place { case corner, center, list, nowhere }

    private static let bar: CGFloat = 20
    private static let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()

    private var alert: AppModes.Alert { modes.isQuiet(app.pkg) && modes.showsBanner(app.pkg) ? .quiet : modes.alert(of: app.pkg) }

    /// With several phones each has a word of its own on top of the app's.
    private var phoneAlerts: String? { state.focusedDevice.flatMap { Store.shared.alerts(from: $0.id) } }

    private var place: Place {
        guard app.mode != .off, SharedSettings.shared[.notifications], phoneAlerts != "off" else { return .nowhere }
        let silenced = phoneAlerts == "history" || state.notificationsAuthorized == false
        switch silenced ? .none : alert {
        case .banner: return Snooze.active ? .center : .corner
        case .quiet: return .center
        case .none: return modes.keepsHistory(app.pkg) ? .list : .nowhere
        }
    }

    private var outcome: String {
        if !SharedSettings.shared[.notifications] { return String(localized: "Phone notifications are off on this Mac.") }
        if app.mode == .off { return String(localized: "Nothing from this app leaves the phone.") }
        switch place {
        case .corner:
            return phoneAlerts != "silent" && Store.shared.notificationSound && AlertSound.name(for: app.pkg) != nil
                ? String(localized: "A banner appears and a sound plays.") : String(localized: "A banner appears without a sound.")
        case .center: return String(localized: "It waits in Notification Center, without a banner or a sound.")
        case .list: return String(localized: "No alert. It waits in AndroMac’s panel and history.")
        case .nowhere: return String(localized: "Nothing is shown on this Mac.")
        }
    }

    var body: some View {
        VStack(spacing: Theme.Space.medium) {
            ZStack(alignment: .topTrailing) {
                Desktop.colors(dark: scheme == .dark)
                HStack {
                    Spacer()
                    Text(Self.noon, format: .dateTime.hour().minute())
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, Theme.Space.medium)
                .frame(height: Self.bar)
                .background(.black.opacity(0.18))
                scene.id(place)
                    .padding(.top, Self.bar)
                    .transition(reduceMotion ? .opacity : .move(edge: place == .corner ? .trailing : .top).combined(with: .opacity))
            }
            .frame(height: 148 + Self.bar)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous))
            .animation(reduceMotion ? nil : Theme.Motion.unfold, value: place)
            Text(outcome).font(Theme.Font.label).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: outcome))
    }

    @ViewBuilder
    private var scene: some View {
        switch place {
        case .corner:
            card.glassSurface(in: shape).padding(Theme.Space.medium)
        case .center:
            VStack(alignment: .leading, spacing: Theme.Space.small) {
                Text("Notification Center").font(Theme.Font.heading).foregroundStyle(.white)
                card.glassSurface(in: shape)
            }
            .padding(Theme.Space.medium)
        case .list:
            VStack(alignment: .leading, spacing: Theme.Space.small) {
                Text(verbatim: "AndroMac").font(Theme.Font.heading)
                card.contentSurface(in: shape)
            }
            .padding(Theme.Space.medium)
            .glassSurface(in: UnevenRoundedRectangle(
                bottomLeadingRadius: Theme.Radius.panel, bottomTrailingRadius: Theme.Radius.panel, style: .continuous))
            .padding(.trailing, Theme.Space.medium)
        case .nowhere:
            Image(systemName: "bell.slash.fill").font(.largeTitle).foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous) }

    /// What `NotificationMirror` puts on a banner, in the system's arrangement.
    private var card: some View {
        let last = history.entries.first { $0.pkg == app.pkg && !$0.title.isEmpty }
        let words = NotificationMirror.words(
            app: app.label, title: last?.title ?? String(localized: "Sender"),
            text: NotificationText.oneLine(last?.text ?? String(localized: "The message is shown here.")),
            redacted: app.mode == .titleOnly, nameOnly: appNameOnly && place != .list)
        let own = place == .list || NotificationMirror.showsSender || Store.shared.ownNames && AppBanners.shared.available
        return HStack(spacing: Theme.Space.small) {
            if own { AppIcon(pkg: app.pkg, fallback: app.label, size: 34) } else {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 38, height: 38)
            }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: Theme.Space.tight) {
                    Text(words.title).fontWeight(.semibold)
                    Spacer(minLength: 0)
                    Text("now").font(Theme.Font.label).foregroundStyle(.secondary)
                }
                if !words.subtitle.isEmpty { Text(words.subtitle).fontWeight(.medium) }
                if !words.body.isEmpty { Text(words.body) }
            }
            .lineLimit(1)
            if !own { AppIcon(pkg: app.pkg, fallback: app.label, size: 30) }
        }
        .font(Theme.Font.body)
        .padding(Theme.Space.medium)
        .frame(width: 316)
    }
}
