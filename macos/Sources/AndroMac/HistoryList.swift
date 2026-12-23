// SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
// SPDX-License-Identifier: GPL-3.0-or-later
// Additional terms under GPLv3 section 7: see NOTICE.

import AndroMacKit
import AppKit
import SwiftUI

// MARK: - Notifications

/// A day's name over its rows. A row itself: as a section header it stuck under the toolbar with a
/// background and a hard line of its own.
struct DayHeading: View {
    let day: Date

    var body: some View {
        Text(HistoryList.heading(day))
            .font(Theme.Font.body.weight(.semibold))
            .foregroundStyle(Theme.detail)
            .padding(.leading, Theme.Space.small)
            .accessibilityAddTraits(.isHeader)
            .listRowInsets(EdgeInsets(top: Theme.Space.small, leading: 0, bottom: Theme.Space.tight, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .selectionDisabled()
    }
}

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
        Group {
            // Straight under the toolbar, so it scrolls beneath it like any Mac list. Rows are keyed by
            // their whole content, not the notification key: the list keeps a row's measured height
            // for as long as its identity lasts, so a notification updated in place (short text, then
            // the long one) stayed at the old height and showed half a line until it was scrolled.
            ScrollViewReader { proxy in
                List {
                    ForEach(historyDays(matches, date: \.date), id: \.day) { group in
                        Section {
                            DayHeading(day: group.day)
                            ForEach(group.entries, id: \.self) { entry in
                                // As in the panel: shown greyed, with the reason on hover, once the phone no longer has it.
                                let showActions = !entry.buttons.isEmpty
                                HistoryRow(entry: entry, showActions: showActions, selected: highlighted == entry.id)
                                    // The panel's swipe, so Clear looks and moves the same in both places.
                                    .swipeToRemove(pointer: false, room: HistoryRow.room) { Self.remove(entry) }
                                    // The row's own top and leading room holds the × (HistoryRow.closeRoom).
                                    .listRowInsets(EdgeInsets(
                                        top: 0, leading: -Theme.listInset,
                                        bottom: 0, trailing: Theme.Space.small
                                    ))
                                    .listRowBackground(Color.clear)
                                    // After the swipe: under it the lines between the cards came back.
                                    .listRowSeparator(.hidden)
                                    .contextMenu { NotificationAppMenu(entry: entry) { Self.remove(entry) } }
                            }
                        }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .softScrollEdges()
                .pageBar { if options.count > 1 { chips(options) } }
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
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : Theme.Motion.unfold) { NotificationHistory.shared.remove(ids: [entry.id]) }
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
    /// The room for an opened picture. An avatar or a logo stays a thumbnail: blown up it is a blur.
    private var largePicture: CGSize? {
        NotificationPicture.largeSize(entry, fitting: CGSize(width: Theme.Size.rowPicture * 8, height: Theme.Size.rowPicture * 6))
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : Theme.Motion.unfold) { expanded.toggle() }
    }

    var body: some View {
        let text = NotificationText.tidy(entry.text)
        let large = largePicture
        let foldable = large != nil || NotificationText.isLong(text, foldedLines: Self.foldedLines)
        HStack(alignment: .top, spacing: Theme.Space.medium) {
            AppIcon(pkg: entry.pkg, fallback: entry.app, size: Theme.Size.rowIcon)
            VStack(alignment: .leading, spacing: Theme.Space.hair) {
                // The time on the card's corner whatever sits under it, as in Notification Center.
                HStack(spacing: Theme.Space.tight) {
                    Text(entry.app).lineLimit(1)
                    Spacer(minLength: Theme.Space.small)
                    RelativeTime(date: entry.date).fixedSize()
                    // Notification Center's own way to the rest: an arrow at the card's corner.
                    if foldable {
                        Button(action: toggle) {
                            Image(systemName: "chevron.down")
                                .font(Theme.Font.caption.weight(.semibold))
                                .rotationEffect(.degrees(expanded ? 180 : 0))
                                .frame(width: Theme.Size.capsule, height: Theme.Size.capsule)
                                .contentShape(Circle())
                                .hoverCircle()
                        }
                        .buttonStyle(.plain)
                        .help(expanded ? "Show less" : "Show more")
                        .accessibilityLabel(expanded ? Text("Show less") : Text("Show more"))
                        .padding(.vertical, -3)
                    }
                }
                .font(Theme.Font.label)
                .foregroundStyle(Theme.detail)
                .contentShape(Rectangle())
                .onTapGesture { if foldable { toggle() } }
                HStack(alignment: .center, spacing: Theme.Space.medium) {
                VStack(alignment: .leading, spacing: Theme.Space.hair) {
                if !entry.title.isEmpty {
                    Text(entry.title).font(.headline).lineLimit(2)
                }
                // Tidied here too, for entries saved before the Mac trimmed on arrival.
                if !entry.text.isEmpty {
                    Text(text)
                        .font(.body)
                        .lineLimit(expanded ? nil : Self.foldedLines)
                        .textSelection(.enabled)
                }
                // Opened, the picture is shown whole under the text, as large as the card allows.
                if expanded, let large {
                    NotificationPicture(entry: entry, size: max(large.width, large.height), box: large)
                        .padding(.top, Theme.Space.small)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)))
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
                if entry.image != nil, large == nil {
                    NotificationPicture(entry: entry, size: Theme.Size.rowPicture)
                } else if entry.image != nil, !expanded {
                    Button(action: toggle) {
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
                // The card a banner led to lights up for a moment.
                RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
                    .fill(.tint.opacity(0.16))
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
                    .transition(.opacity)
            }
        }
        // Room for the × to reach past the card's corner: the list clips each row at its own
        // bounds, and a button reaching past them lost its top half.
        .padding(.top, Self.closeRoom)
        .padding(.leading, Self.room.leading)
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : Theme.Motion.hover, value: hovered)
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
