// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

// MARK: - Notifications

struct HistoryList: View {

    @ObservedObject private var history = NotificationHistory.shared
    /// The window's search field, which belongs to the window rather than to the page.
    @Binding var query: String
    @State private var highlighted: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The app the list is narrowed to; nil is every app.
    @State private var app: String?

    /// The apps in the history, in the order they last sent something.
    private var apps: [String] {
        var seen: [String] = []
        for entry in history.entries where !seen.contains(entry.app) {
            seen.append(entry.app)
            if seen.count == 6 { break }
        }
        return seen
    }

    var body: some View {
        let options = apps
        let matches = history.matching(query, app: app.flatMap { options.contains($0) ? $0 : nil })
        VStack(spacing: 0) {
            if options.count > 1 { chips(options) }
            // Straight under the toolbar, so it scrolls beneath it like any Mac list. Rows are keyed by
            // their whole content, not the notification key: the list keeps a row's measured height
            // for as long as its identity lasts, so a notification updated in place (short text, then
            // the long one) stayed at the old height and showed half a line until it was scrolled.
            ScrollViewReader { proxy in
                List {
                    ForEach(historyDays(matches, date: \.date), id: \.day) { group in
                        Section {
                            ForEach(group.entries, id: \.self) { entry in
                                // As in the panel: shown greyed, with the reason on hover, once the phone no longer has it.
                                let showActions = !entry.buttons.isEmpty
                                HistoryRow(entry: entry, showActions: showActions, selected: highlighted == entry.id)
                                    // The row's own top and leading room holds the × (HistoryRow.closeRoom).
                                    .listRowInsets(EdgeInsets(
                                        top: 0, leading: -Theme.listInset,
                                        bottom: 0, trailing: Theme.Space.small
                                    ))
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                    // The panel's swipe, so Clear looks and moves the same in both places.
                                    .swipeToRemove(pointer: false, room: HistoryRow.room) { Self.remove(entry) }
                                    .contextMenu { NotificationAppMenu(entry: entry) { Self.remove(entry) } }
                            }
                        } header: {
                            Text(Self.heading(group.day))
                                .font(Theme.Font.body.weight(.semibold))
                                .foregroundStyle(Theme.detail)
                                .padding(.leading, Theme.Space.small)
                        }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .softScrollEdges()
                .emptyState(
                    matches.isEmpty,
                    symbol: history.entries.isEmpty ? "bell.slash" : "magnifyingglass",
                    message: history.entries.isEmpty
                        ? String(localized: "Notifications from your phone appear here.")
                        : String(localized: "No notifications match your search.")
                )
                .onChange(of: history.reveal?.token, initial: true) {
                    guard history.reveal != nil else { return }
                    query = ""
                    app = nil
                    highlighted = nil
                }
                // Wait for both the disk load and the unfiltered List to commit before scrolling.
                .task(id: query.isEmpty && app == nil && (history.loaded || DemoMode.isOn) ? history.reveal?.token : nil) {
                    guard query.isEmpty, app == nil, history.loaded || DemoMode.isOn,
                          let request = history.reveal else { return }
                    defer {
                        if history.reveal?.token == request.token { history.reveal = nil }
                    }
                    guard let target = matches.first(where: { $0.matchesBanner(id: request.id, peer: request.peer) }) else { return }
                    proxy.scrollTo(target, anchor: .center)
                    highlighted = target.id
                    try? await Task.sleep(for: .seconds(1.4))
                    guard history.reveal?.token == request.token else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) { highlighted = nil }
                }
            }
        }
        .onDisappear { history.endSearch() }
        // A count says something only while a search narrows the list.
        .onAppear { history.prune() }
        .navigationSubtitle(query.isEmpty ? Text(verbatim: "") : Text("\(matches.count) / \(history.entries.count)"))
    }

    fileprivate static func remove(_ entry: NotificationHistory.Entry) {
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .snappy(duration: 0.25)) { NotificationHistory.shared.remove(ids: [entry.id]) }
    }

    /// Filters stay in the content layer below the window toolbar.
    private func chips(_ apps: [String]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Space.small) {
                chip(String(localized: "All"), selected: app == nil) { app = nil }
                ForEach(apps, id: \.self) { name in
                    chip(name, selected: app == name) { app = name }
                }
            }
            .padding(.horizontal, Theme.Space.xxlarge)
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .padding(.top, Theme.Space.small)
        .padding(.bottom, Theme.Space.tight)
    }

    private static let chipLabelWidth: CGFloat = 130

    @ViewBuilder
    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(Theme.Font.label.weight(.medium))
                .lineLimit(1)
                .frame(maxWidth: Self.chipLabelWidth, minHeight: Theme.Size.sectionTitle)
                .padding(.horizontal, Theme.Space.medium)
                .background(selected ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.primary.opacity(0.06)), in: Capsule())
                .overlay { if selected { Capsule().strokeBorder(.tint) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .help(Text(verbatim: title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    static func heading(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return String(localized: "Today") }
        if calendar.isDateInYesterday(day) { return String(localized: "Yesterday") }
        return day.formatted(date: .complete, time: .omitted)
    }
}

/// A notification as Notification Center draws one: a flat card, the icon, then app and
/// time on one line over the title and text, the code to copy and the picture at the trailing
/// edge, and × on the card's corner under the pointer. The newest with a code is tinted.
struct HistoryRow: View {
    let entry: NotificationHistory.Entry
    let showActions: Bool
    let selected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copied = false
    @State private var hovered = false
    /// A long notification shows its first lines until opened, as Notification Center folds one.
    @State private var expanded = false
    /// Half the × button: how far it reaches past the card's corner.
    static let closeRoom = Theme.Space.small
    /// The row starts at the pane's edge, so that a swiped card can leave under it.
    static let room = EdgeInsets(top: closeRoom, leading: Theme.listInset + closeRoom, bottom: 0, trailing: 0)

    private var code: String? { VerificationCode.find(title: entry.title, text: entry.text) }

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.medium) {
            AppIcon(pkg: entry.pkg, fallback: entry.app, size: Theme.Size.rowIcon)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                // The time on the card's corner whatever sits under it, as in Notification Center.
                HStack(spacing: Theme.Space.tight) {
                    Text(entry.app).lineLimit(1)
                    Spacer(minLength: Theme.Space.small)
                    RelativeTime(date: entry.date).fixedSize()
                }
                .font(Theme.Font.label)
                .foregroundStyle(Theme.detail)
                HStack(alignment: .center, spacing: Theme.Space.medium) {
                VStack(alignment: .leading, spacing: Theme.Space.hair) {
                if !entry.title.isEmpty {
                    Text(entry.title).font(.headline).lineLimit(2)
                }
                // Tidied here too, for entries saved before the Mac trimmed on arrival.
                if !entry.text.isEmpty {
                    let text = NotificationText.tidy(entry.text)
                    Text(text)
                        .font(.body)
                        .lineLimit(expanded ? nil : Self.foldedLines)
                        .textSelection(.enabled)
                    if NotificationText.isLong(text, foldedLines: Self.foldedLines) {
                        Button {
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { expanded.toggle() }
                        } label: {
                            Text(expanded ? "Show less" : "Show more")
                                .frame(minHeight: Theme.Size.actionRow).contentShape(Rectangle())
                        }
                        .buttonStyle(.link)
                        .font(Theme.Font.label)
                    }
                }
                // Opened, the picture is shown whole under the text, as large as the card allows.
                if expanded, entry.image != nil {
                    NotificationPicture(entry: entry, size: Theme.Size.rowPicture * 6, fit: true)
                        .padding(.top, Theme.Space.small)
                        .transition(.opacity)
                }
                // Only while the phone still has the notification: a dead button is just grey.
                if showActions {
                    NotificationActions(entry: entry)
                        .padding(.top, Theme.Space.tight)
                }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let code { CodeCopyPill(code: code, copied: copied, wide: true) { copy(code) } }
                else if let link = NotificationHistory.link(entry) { OpenLinkButton(url: link) }
                if entry.image != nil, !expanded {
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { expanded = true }
                    } label: {
                        NotificationPicture(entry: entry, size: Theme.Size.rowPicture)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Show the picture"))
                    .help("Show the picture")
                }
                }
            }
        }
        .padding(.horizontal, Theme.Space.large)
        .padding(.vertical, Theme.Space.medium)
        .background {
            Color.clear.contentSurface(in: RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
        }
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
                    .strokeBorder(.tint, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        // The panel's own ×, on the card's rounded corner as Notification Center puts it: the
        // overlay sits on the card, not on the room around it, whose corner is off the card.
        .overlay(alignment: .topLeading) {
            if hovered {
                ClearCorner(all: false) { HistoryList.remove(entry) }
                    .offset(x: -6, y: -6)
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        // Room for the × to reach past the card's corner: the list clips each row at its own
        // bounds, and a button reaching past them lost its top half.
        .padding(.top, Self.closeRoom)
        .padding(.leading, Self.room.leading)
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.12), value: hovered)
        .accessibilityElement(children: .contain)
    }

    private static let foldedLines = 4

    /// To the Mac clipboard only, as in the panel: the code came from the phone and goes no further.
    private func copy(_ code: String) {
        Task {
            await ClipboardWatcher.shared.restore(code)
            copied = true
            try? await Task.sleep(for: .milliseconds(1200))
            copied = false
        }
    }
}
